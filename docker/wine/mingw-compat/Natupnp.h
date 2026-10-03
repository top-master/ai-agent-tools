/*
 * Minimal MinGW compatibility stub for <Natupnp.h> (Windows UPnP NAT COM).
 *
 * mingw-w64 (Debian 12) does not ship this Windows-SDK header. This provides
 * just enough of the IUPnPNAT / IStaticPortMappingCollection interfaces (plus
 * the CLSID/IID) for code that adds a UPnP static port mapping to compile and
 * link. The virtual-method order matches the real interfaces, so a runtime
 * CoCreateInstance call still dispatches to the correct vtable slots.
 *
 * This is a toolchain gap, not a bug in the code that includes it, so it lives
 * with the cross tooling rather than in any project or submodule.
 */
#ifndef _NATUPNP_H_MINGW_STUB
#define _NATUPNP_H_MINGW_STUB

#include <oaidl.h> /* IDispatch, IUnknown, BSTR, VARIANT_BOOL, HRESULT, GUID */

#ifdef __cplusplus

struct IStaticPortMapping : public IDispatch {
};

struct IStaticPortMappingCollection : public IDispatch {
    virtual HRESULT STDMETHODCALLTYPE get__NewEnum(IUnknown **ppUnk) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_Item(long lExternalPort, BSTR bstrProtocol,
        IStaticPortMapping **ppInstance) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_Count(long *plCount) = 0;
    virtual HRESULT STDMETHODCALLTYPE Remove(long lExternalPort, BSTR bstrProtocol) = 0;
    virtual HRESULT STDMETHODCALLTYPE Add(long lExternalPort, BSTR bstrProtocol,
        long lInternalPort, BSTR bstrInternalClient, VARIANT_BOOL bEnabled,
        BSTR bstrDescription, IStaticPortMapping **ppInstance) = 0;
};

struct IUPnPNAT : public IDispatch {
    virtual HRESULT STDMETHODCALLTYPE get_StaticPortMappingCollection(
        IStaticPortMappingCollection **ppInstance) = 0;
};

#endif /* __cplusplus */

/*
 * Weak (selectany) GUID definitions so the sole includer links without the
 * Windows uuid.lib, which mingw does not carry these symbols in.
 */
EXTERN_C const GUID DECLSPEC_SELECTANY CLSID_UPnPNAT =
    { 0xAE1E00AA, 0x3FD5, 0x403C, { 0x8A, 0x27, 0x2B, 0xBD, 0xC3, 0x0C, 0xD0, 0xE1 } };
EXTERN_C const GUID DECLSPEC_SELECTANY IID_IUPnPNAT =
    { 0xB171C812, 0xCC76, 0x485A, { 0x94, 0xD8, 0xB6, 0xB3, 0xA2, 0x79, 0x4E, 0x99 } };

#endif /* _NATUPNP_H_MINGW_STUB */
