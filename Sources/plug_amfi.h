#pragma once
#include <stdint.h>
#include <stddef.h>
#include <sys/types.h>

// Private code-signing syscall used only for read-only flag probes and the
// gated experimental AMFI trigger. See Sources/AMFIExperimental.swift.
extern int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);
