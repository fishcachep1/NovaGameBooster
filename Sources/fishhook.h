// fishhook.h — Facebook PLT rebinding (no .text modification)
// Source: github.com/facebook/fishhook (MIT)
// Including verbatim header; .c compiled separately in build script.
#pragma once
#include <stddef.h>
#include <stdint.h>

struct rebinding {
    const char *name;
    void *replacement;
    void **replaced;
};

int rebind_symbols(struct rebinding bindings[], size_t count);
int rebind_symbols_image(void *header, intptr_t slide,
                          struct rebinding bindings[], size_t count);
