typedef unsigned int UINT;
__declspec(dllimport) long __stdcall D3D11CreateDevice(void *, int, void *, UINT, const UINT *, UINT, UINT, void **, UINT *, void **);
__declspec(dllimport) void __stdcall ExitProcess(UINT);
int mainCRTStartup(void) {
    void *device = 0, *context = 0;
    UINT level = 0;
    long hr = D3D11CreateDevice(0, 1, 0, 0, 0, 0, 7, &device, &level, &context);
    ExitProcess(hr < 0 || !device || !context ? 1 : level < 0xb000 ? 2 : 0);
    return 1;
}
