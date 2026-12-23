// tcc_race_escape.h — CVE-2026-132413: TCC race condition → sandbox escape
// "An app may be able to access protected user data" — the TCC database
// race allows bypassing sandbox restrictions.
// Fixed in iOS 27.1, live on beta 3.

#ifndef TCC_RACE_ESCAPE_H
#define TCC_RACE_ESCAPE_H

#include <stdint.h>
#include <stdbool.h>

typedef struct {
    bool tcc_reachable;      // TCC service is accessible
    bool race_won;           // race condition was won
    bool escape_ok;          // sandbox restrictions bypassed
    int  attempts;           // number of race attempts made
    char detail[256];
} tcc_race_escape_result_t;

/// Probe whether the TCC race path is viable.
tcc_race_escape_result_t tcc_race_escape_probe(void);

/// Attempt the TCC race (may need multiple attempts).
tcc_race_escape_result_t tcc_race_escape_trigger(void);

/// Check if escape via TCC race is active.
bool tcc_race_escape_is_escaped(void);

/// Teardown.
void tcc_race_escape_teardown(void);

#endif
