#!/bin/sh

wine_ipv6_setup() {
    if [ ! -r "${WINE_IPV6_LIBRARY:-}" ]; then
        echo 'IPv6 bridge library is missing.' >&2
        return 1
    fi
    LD_PRELOAD="$WINE_IPV6_LIBRARY${LD_PRELOAD:+:$LD_PRELOAD}"
    export LD_PRELOAD
}
