#define _GNU_SOURCE
#include <dlfcn.h>
#include <fenv.h>
#include <gnu/libc-version.h>
#include <immintrin.h>
#include <inttypes.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Inspect the reference process and the resolved IRELATIVE slot of this exact ELF. */
int main(int argc, char **argv) {
    void *libm = dlopen("libm.so.6", RTLD_NOW | RTLD_LOCAL);
    void *symbol = libm ? dlsym(libm, "log1p") : NULL;
    Dl_info info;
    if (!symbol || !dladdr(symbol, &info)) return 2;
    if (argc == 3 && strcmp(argv[1], "--inspect") == 0) {
        uintptr_t image = (uintptr_t)info.dli_fbase;
        uintptr_t target;
        unsigned short control;
        __asm__ volatile("fnstcw %0" : "=m"(control));
        memcpy(&target, (void *)(image + strtoul(argv[2], NULL, 16)), sizeof target);
        printf("glibc=%s path=%s public=0x%" PRIxPTR " actual=0x%" PRIxPTR "\n",
               gnu_get_libc_version(), info.dli_fname, (uintptr_t)symbol - image, target - image);
        printf("FE_ROUND=%d MXCSR=0x%08x X87_CW=0x%04x\n", fegetround(), _mm_getcsr(), control);
        return 0;
    }
    double (*log_one_plus)(double);
    memcpy(&log_one_plus, &symbol, sizeof symbol);
    uint64_t input;
    while (scanf("%" SCNx64, &input) == 1) {
        double x, y;
        uint64_t output;
        memcpy(&x, &input, sizeof x);
        y = log_one_plus(x);
        memcpy(&output, &y, sizeof output);
        printf("%016" PRIx64 "\n", output);
    }
    return ferror(stdin) || ferror(stdout);
}
