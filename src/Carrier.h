#pragma once
// No identifiers escape the local read/verification routine.
typedef struct PocketLine {
    int slot,carrier;
    char selector[80];
    int profile; // 1-based pocketProfiles index, zero on every failure
} PocketLine;
enum {
    READ_OK=0, READ_MODEL=1, READ_RESPONSE=2, READ_COUNT=3, READ_ROW=4,
    READ_LINE=5, READ_SLOT=6, READ_BUNDLE=7, READ_FIELDS=8, READ_MISMATCH=9
};
int pocketCarrier(void *ld,PocketLine *out,void (*mark)(int));
