#define _GNU_SOURCE
#include <arpa/inet.h>
#include <dlfcn.h>
#include <errno.h>
#include <netdb.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stddef.h>
#include <string.h>
#include <sys/socket.h>

static int (*resolve_next)(const char *, const char *, const struct addrinfo *,
                           struct addrinfo **);
static void (*free_next)(struct addrinfo *);
static int (*connect_next)(int, const struct sockaddr *, socklen_t);
static pthread_once_t symbols_once = PTHREAD_ONCE_INIT;

static void load_symbols(void)
{
    resolve_next = dlsym(RTLD_NEXT, "getaddrinfo");
    free_next = dlsym(RTLD_NEXT, "freeaddrinfo");
    connect_next = dlsym(RTLD_NEXT, "connect");
}

static int public_ipv4(const struct in_addr *address)
{
    unsigned long value = ntohl(address->s_addr);
    return (value >> 24) != 0 && (value >> 24) != 10
        && (value >> 24) != 127 && (value >> 24) < 224
        && (value >> 16) != 0xa9fe && (value >> 16) != 0xc0a8
        && (value >> 20) != 0xac1;
}

int getaddrinfo(const char *node, const char *service,
                const struct addrinfo *hints, struct addrinfo **result)
{
    struct addrinfo lookup = {0};
    struct addrinfo *ipv4 = NULL, *synthetic = NULL, *tail = NULL;
    struct addrinfo *native = NULL, *item;
    struct in_addr number4;
    struct in6_addr number6;
    int status;
    pthread_once(&symbols_once, load_symbols);
    if (!resolve_next || !free_next) {
        errno = ENOSYS;
        return EAI_SYSTEM;
    }
    if (!node || !result || (hints && hints->ai_family != AF_INET6
                             && hints->ai_family != AF_UNSPEC)
        || inet_pton(AF_INET, node, &number4) == 1
        || inet_pton(AF_INET6, node, &number6) == 1
        || strcmp(node, "localhost") == 0) {
        return resolve_next(node, service, hints, result);
    }
    status = resolve_next(node, service, hints, &native);
    if (hints) lookup = *hints;
    lookup.ai_family = AF_INET;
    lookup.ai_flags &= ~(AI_ADDRCONFIG | AI_V4MAPPED | AI_ALL);
    lookup.ai_addr = NULL;
    lookup.ai_canonname = NULL;
    lookup.ai_next = NULL;
    if (resolve_next(node, service, &lookup, &ipv4) == 0) {
        for (item = ipv4; item; item = item->ai_next) {
            char text[INET6_ADDRSTRLEN];
            struct addrinfo numeric = {0}, *part = NULL, *end;
            const struct sockaddr_in *address = (const struct sockaddr_in *)item->ai_addr;
            struct in6_addr mapped = {{0}};
            if (!public_ipv4(&address->sin_addr)) continue;
            mapped.s6_addr[1] = 0x64;
            mapped.s6_addr[2] = 0xff;
            mapped.s6_addr[3] = 0x9b;
            memcpy(mapped.s6_addr + 12, &address->sin_addr, 4);
            if (!inet_ntop(AF_INET6, &mapped, text, sizeof(text))) continue;
            numeric.ai_family = AF_INET6;
            numeric.ai_socktype = item->ai_socktype;
            numeric.ai_protocol = item->ai_protocol;
            numeric.ai_flags = AI_NUMERICHOST;
            if (resolve_next(text, service, &numeric, &part) != 0) continue;
            if (tail) tail->ai_next = part;
            else synthetic = part;
            for (end = part; end->ai_next; end = end->ai_next) {}
            tail = end;
        }
        free_next(ipv4);
    }
    if (synthetic) {
        tail->ai_next = native;
        *result = synthetic;
        return 0;
    }
    if (status == 0) *result = native;
    return status;
}

int connect(int fd, const struct sockaddr *address, socklen_t length)
{
    static const unsigned char prefix[12] = {0, 0x64, 0xff, 0x9b};
    pthread_once(&symbols_once, load_symbols);
    if (!connect_next) {
        errno = ENOSYS;
        return -1;
    }
    if (address && address->sa_family == AF_INET6
        && length >= sizeof(struct sockaddr_in6)) {
        const struct sockaddr_in6 *source = (const struct sockaddr_in6 *)address;
        if (memcmp(source->sin6_addr.s6_addr, prefix, sizeof(prefix)) == 0) {
            struct sockaddr_in6 destination = *source;
            int disabled = 0;
            memset(destination.sin6_addr.s6_addr, 0, 10);
            destination.sin6_addr.s6_addr[10] = 0xff;
            destination.sin6_addr.s6_addr[11] = 0xff;
            setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &disabled, sizeof(disabled));
            return connect_next(fd, (const struct sockaddr *)&destination, sizeof(destination));
        }
    }
    return connect_next(fd, address, length);
}
