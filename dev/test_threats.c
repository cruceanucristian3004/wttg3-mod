// Checks threats.c without running the game. Each argument is a game exe, which
// is only mapped into memory: none of its code runs.
#include "../files/mod/WTTG3SiteTracker/native/threats.c"
#include <stdio.h>
#include <stddef.h>

static int failures = 0;
static void check(const char *what, int ok) {
    printf("%s: %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failures++;
}

static void feed(const char *hex) {
    for (; *hex; hex++) add_digit(*hex <= '9' ? *hex - '0' : *hex - 'a' + 10);
}

int main(int argc, char **argv) {
    for (int i = 1; i < argc; i++) {
        const uint8_t *base = (const uint8_t *)LoadLibraryExA(argv[i], NULL, DONT_RESOLVE_DLL_REFERENCES);
        const uint8_t *at = base ? find_broadcast(base) : NULL;
        printf("%s\n  found at offset 0x%llX\n", argv[i], at ? (unsigned long long)(at - base) : 0ULL);
        check("function found exactly once", at != NULL);
    }
    reset(NULL);
    feed("7ff6b44e5f20"); next(NULL); feed("1a2b"); next(NULL); feed("2852fa38d40"); next(NULL);
    feed("b"); next(NULL); feed("7");
    check("numbers arrive intact", values[SUBSYSTEM] == 0x7ff6b44e5f20ULL && values[CHANNEL] == 0x1a2b
        && values[MESSAGE_TYPE] == 0x2852fa38d40ULL && values[THREAT] == 11 && values[ACTION] == 7);
    check("bad addresses are refused", send_threat(NULL) == 0);
    reset(NULL);
    check("an empty message is refused", send_threat(NULL) == 0);
    check("message layout", offsetof(ThreatMessage, action) == 1 && offsetof(ThreatMessage, extra) == 8);
    return failures;
}
