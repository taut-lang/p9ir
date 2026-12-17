#ifdef GOAMD64_v2
#define hasPOPCNT 1
#define hasSSE42 1
#endif
#ifdef GOAMD64_v3
#define hasAVX 1
#define hasAVX2 1
#define hasPOPCNT 1
#define hasSSE42 1
#endif
#ifdef GOAMD64_v4
#define hasAVX 1
#define hasAVX2 1
#define hasAVX512F 1
#define hasAVX512BW 1
#define hasAVX512VL 1
#define hasPOPCNT 1
#define hasSSE42 1
#endif
