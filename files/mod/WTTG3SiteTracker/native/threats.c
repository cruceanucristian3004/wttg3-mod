// Sends one of the game's own "threat" messages, for the easter eggs.
//
// Newer versions of the game no longer have the developer commands that did
// this, and a Lua mod can't send this kind of message itself. The game's code
// that reacts to the message is unchanged.
//
// Lua loads this file with package.loadlib. The exports ignore the Lua state, so
// no Lua library is needed: Lua passes numbers one hex digit at a time.

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <string.h>

#define EXPORT __declspec(dllexport)

enum { SUBSYSTEM, CHANNEL, MESSAGE_TYPE, THREAT, ACTION, VALUE_COUNT };

// The start of the game's BroadcastMessageInternal function. -1 matches any byte.
static const int16_t FUNCTION_START[] = {
    0x4C, 0x89, 0x4C, 0x24, 0x20, 0x55, 0x53, 0x57, 0x41, 0x54, 0x41, 0x55, 0x41, 0x57,
    0x48, 0x8D, 0x6C, 0x24, 0xD1, 0x48, 0x81, 0xEC, 0x88, 0x00, 0x00, 0x00,
    0x45, 0x33, 0xFF, 0x49, 0x8B, 0xC1, 0x44, 0x39, 0x3D, -1, -1, -1, -1,
    0x4D, 0x8B, 0xE8, 0x48, 0x8B, 0xDA, 0x4C, 0x8B, 0xE1, 0x74, 0x3C,
    0xC6, 0x44, 0x24, 0x38, 0x01, 0x48, 0x8D, 0x55, 0x0F, 0x4C, 0x89, 0x7C, 0x24, 0x30
};
#define FUNCTION_START_LENGTH (sizeof(FUNCTION_START) / sizeof(FUNCTION_START[0]))

typedef void (*Broadcast)(void *subsystem, uint64_t channel, const void *type, const void *message);

// Matches the game's ThreatDataPayLoad. The extra data stays empty, which is
// what the game's own commands sent.
typedef struct {
    uint8_t threat;
    uint8_t action;
    uint8_t padding[6];
    uint64_t extra[31];
} ThreatMessage;

static uint64_t values[VALUE_COUNT];
static int current = 0;

static const IMAGE_NT_HEADERS64 *headers_of(const uint8_t *base) {
    return (const IMAGE_NT_HEADERS64 *)(base + ((const IMAGE_DOS_HEADER *)base)->e_lfanew);
}

// Returns the function, or NULL unless the pattern appears exactly once.
static const uint8_t *find_broadcast(const uint8_t *base) {
    const IMAGE_NT_HEADERS64 *headers = headers_of(base);
    const IMAGE_SECTION_HEADER *section = IMAGE_FIRST_SECTION(headers);
    const uint8_t *found = NULL;
    for (int i = 0; i < headers->FileHeader.NumberOfSections; i++, section++) {
        if (memcmp(section->Name, ".text", 6) != 0) continue;
        const uint8_t *start = base + section->VirtualAddress;
        const uint8_t *end = start + section->Misc.VirtualSize - FUNCTION_START_LENGTH;
        for (const uint8_t *at = start; at <= end; at++) {
            size_t k = 0;
            while (k < FUNCTION_START_LENGTH && (FUNCTION_START[k] < 0 || at[k] == FUNCTION_START[k])) k++;
            if (k < FUNCTION_START_LENGTH) continue;
            if (found) return NULL;
            found = at;
        }
    }
    return found;
}

// A live game object starts with a pointer into the game's own file.
static int looks_like_object(uint64_t address, const uint8_t *base) {
    uint64_t table = 0;
    if (address < 0x10000 || (address & 7) != 0) return 0;
    __try {
        table = *(const uint64_t *)address;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return 0;
    }
    return table >= (uint64_t)base
        && table < (uint64_t)base + headers_of(base)->OptionalHeader.SizeOfImage;
}

// Clears the numbers before a new message.
EXPORT int reset(void *lua) {
    (void)lua;
    memset(values, 0, sizeof(values));
    current = 0;
    return 0;
}

// Moves on to the next number.
EXPORT int next(void *lua) {
    (void)lua;
    current++;
    return 0;
}

static int add_digit(unsigned digit) {
    if (current < VALUE_COUNT) values[current] = values[current] * 16 + digit;
    return 0;
}

#define DIGIT(name, value) \
    EXPORT int digit_##name(void *lua) { (void)lua; return add_digit(value); }
DIGIT(0, 0) DIGIT(1, 1) DIGIT(2, 2) DIGIT(3, 3) DIGIT(4, 4) DIGIT(5, 5) DIGIT(6, 6) DIGIT(7, 7)
DIGIT(8, 8) DIGIT(9, 9) DIGIT(a, 10) DIGIT(b, 11) DIGIT(c, 12) DIGIT(d, 13) DIGIT(e, 14) DIGIT(f, 15)

// Sends the message. Must run on the game thread. Returning 1 gives Lua its own
// last argument back, which is how Lua knows that it worked.
EXPORT int send_threat(void *lua) {
    static const uint8_t *broadcast = NULL;
    const uint8_t *base = (const uint8_t *)GetModuleHandleW(NULL);
    ThreatMessage message;
    (void)lua;

    if (current != VALUE_COUNT - 1 || values[CHANNEL] == 0) return 0;
    if (values[THREAT] == 0 || values[THREAT] > 13) return 0;
    if (values[ACTION] == 0 || values[ACTION] > 27) return 0;
    if (!looks_like_object(values[SUBSYSTEM], base)) return 0;
    if (!looks_like_object(values[MESSAGE_TYPE], base)) return 0;
    if (!broadcast) broadcast = find_broadcast(base);
    if (!broadcast) return 0;

    memset(&message, 0, sizeof(message));
    message.threat = (uint8_t)values[THREAT];
    message.action = (uint8_t)values[ACTION];
    ((Broadcast)broadcast)((void *)values[SUBSYSTEM], values[CHANNEL],
        (const void *)values[MESSAGE_TYPE], &message);
    return 1;
}
