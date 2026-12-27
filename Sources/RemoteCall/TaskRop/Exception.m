//
//  Exception.m
//  Cyanide
//
//  Created by seo on 4/4/26.
//

#import "../kexploit/kexploit_opa334.h"
#import "Exception.h"
#import "RemoteCall.h"
#import "../LogTextView.h"
#import <Foundation/Foundation.h>
#import <mach/mach.h>
#import <pthread.h>
#import <stdatomic.h>

// xnu-10002.81.5/osfmk/mach/port.h
#define MPO_PROVISIONAL_ID_PROT_OPTOUT     0x8000  /* Opted out of EXCEPTION_IDENTITY_PROTECTED violation for now */

// from pe_main.js
#define EXCEPTION_MSG_SIZE              0x160
#define EXCEPTION_REPLY_SIZE            0x13c

// ---- Round 21: exception-port trap gate/serializer (see Exception.h) -------
// Round 24 (reviewer note E2): _Atomic with C11 atomic_* ops (stdatomic.h),
// matching the round-15 sweep pattern (gKrwNonfatalDepth / g_rc_verbose) —
// this toolchain's GNU __atomic_* builtins reject _Atomic-qualified pointers.
static _Atomic int g_excport_backgrounded = 0;
static _Atomic int g_excport_terminating = 0;
// Round 55: set only while Cyanide is kept running in the background (Keep
// Alive audio) and the backgrounding transition has settled. The deadlock the
// gate prevents is with runningboardd's policy changes AROUND transitions; in
// the steady kept-alive state live tweaks (Gravity, StatBar, ...) may call
// again. Every backgrounded change clears it.
static _Atomic int g_excport_background_live = 0;
// Round 22-regression: teardown-owned exception-port operations (the drain's
// trojan restore, the synthetic exit dispatch, trojan restore in destroy)
// MUST sign even while the gate is blocked — the round-21 gate refusing them
// during backgrounding teardown is precisely what stranded launchd threads
// parked at sentinels and produced the two SIGKILL-of-launchd panics
// (panic-full-2026-10-03-123329 / -123448). This depth counter lets the
// teardown path pass the gate while every other caller stays refused.
// Residual: this re-opens the small ABBA window for teardown-owned ops —
// accepted; the proven-fatal alternative is a parked sentinel thread.
static _Atomic int g_excport_teardown_depth = 0;
// Review F-04/F-07: the bypass is OWNER-SCOPED. Only a thread that called
// excport_teardown_bypass_begin() may pass the gate while it is blocked.
// The original process-wide check let an unrelated live-tweak call reach
// remote_pac/thread_create during teardown -- the runningboardd ABBA window
// this gate exists to close. Only teardown-owned work enters the bypass, on
// the thread doing it: destroy/abandon, the init-abort re-park, and the
// background-detach / fastkill teardown holds. The late-trap responder never
// signs (it replies with each thread's own state), and live calls -- including
// their crash re-park -- stay behind the gate.
static __thread int t_excport_teardown_depth = 0;
static pthread_mutex_t g_excport_mutex = PTHREAD_MUTEX_INITIALIZER;

void excport_teardown_bypass_begin(const char *where)
{
    int depth = ++t_excport_teardown_depth;
    atomic_fetch_add(&g_excport_teardown_depth, 1);
    if (depth == 1 && excport_gate_blocked())
        printf("[EXCPORT] gate: teardown bypass ACTIVE on thread %p (%s) — "
               "only this thread's exception-port ops are admitted\n",
               (void *)pthread_self(), where ?: "teardown");
}

void excport_teardown_bypass_end(const char *where)
{
    if (t_excport_teardown_depth <= 0) {
        // A foreign/unpaired end must not change the owner's permission or the
        // diagnostic depth: that was F-07's "stray end prematurely reopens the
        // gate" bug.
        printf("[EXCPORT] gate: teardown bypass end (%s) on a thread that "
               "didn't begin one — ignored\n", where ?: "teardown");
        return;
    }
    t_excport_teardown_depth--;
    int depth = atomic_fetch_sub(&g_excport_teardown_depth, 1) - 1;
    if (depth < 0) {   // unpaired end — clamp, scream
        atomic_store(&g_excport_teardown_depth, 0);
        printf("[EXCPORT] gate: teardown bypass UNDERFLOW (%s) — unpaired "
               "begin/end, clamped to 0\n", where ?: "teardown");
    }
}

static bool excport_gate_blocked_for_caller(const char *what)
{
    if (t_excport_teardown_depth > 0) {
        // The caller is the teardown owner (or a nested helper that explicitly
        // entered the bypass on this thread). Admit it.
        (void)what;
        return false;
    }
    return excport_gate_blocked();
}

void excport_gate_set_backgrounded(bool backgrounded)
{
    if (atomic_exchange(&g_excport_background_live, 0))
        printf("[EXCPORT] gate: background live calls closed (lifecycle change)\n");
    int prev = atomic_exchange(&g_excport_backgrounded, backgrounded ? 1 : 0);
    if (prev != (backgrounded ? 1 : 0))
        printf("[EXCPORT] gate: backgrounded=%d — own-process exception-port "
               "traps %s\n", backgrounded ? 1 : 0,
               backgrounded ? "now REFUSED" : "allowed again");
}

void excport_gate_set_terminating(void)
{
    if (!atomic_exchange(&g_excport_terminating, 1))
        printf("[EXCPORT] gate: terminating — own-process exception-port traps "
               "now REFUSED\n");
}

void excport_gate_set_background_live(bool allowed)
{
    // Only meaningful while backgrounded: a foreground gate is open anyway.
    if (allowed && atomic_load(&g_excport_backgrounded) == 0) return;
    int prev = atomic_exchange(&g_excport_background_live, allowed ? 1 : 0);
    if (prev != (allowed ? 1 : 0))
        printf("[EXCPORT] gate: background live calls %s\n",
               allowed ? "ALLOWED (kept alive, transition settled)" : "closed");
}

bool excport_gate_blocked(void)
{
    if (atomic_load(&g_excport_terminating) != 0) return true;
    return atomic_load(&g_excport_backgrounded) != 0 &&
           atomic_load(&g_excport_background_live) == 0;
}

void excport_gate_snapshot(int *backgrounded, int *terminating)
{
    if (backgrounded) *backgrounded = atomic_load(&g_excport_backgrounded);
    if (terminating) *terminating = atomic_load(&g_excport_terminating);
}

bool excport_op_begin(const char *what)
{
    if (excport_gate_blocked_for_caller(what)) {
        printf("[EXCPORT] refusing %s: app backgrounded/terminating\n",
               what ?: "op");
        return false;
    }
    pthread_mutex_lock(&g_excport_mutex);
    // Re-check under the mutex: a lifecycle transition may have landed while
    // we waited for the previous operation to finish.
    if (excport_gate_blocked_for_caller(NULL)) {
        pthread_mutex_unlock(&g_excport_mutex);
        printf("[EXCPORT] refusing %s: lifecycle transition landed while "
               "waiting\n", what ?: "op");
        return false;
    }
    return true;
}

void excport_op_end(void)
{
    pthread_mutex_unlock(&g_excport_mutex);
}

mach_port_t create_exception_port(void)
{
    mach_port_options_t options = {
        .flags = MPO_INSERT_SEND_RIGHT | MPO_PROVISIONAL_ID_PROT_OPTOUT,
        .mpl   = { .mpl_qlimit = 0 }
    };

    mach_port_t exceptionPort = MACH_PORT_NULL;

    kern_return_t kr = mach_port_construct(mach_task_self_, &options, 0, &exceptionPort);
    if (kr != KERN_SUCCESS)
    {
        printf("[%s:%d] Failed to create exception port: %s (kr=%d)", __FUNCTION__, __LINE__, mach_error_string(kr), kr);
        return MACH_PORT_NULL;
    }

    return exceptionPort;
}

void destroy_exception_port(mach_port_t exceptionPort)
{
    if (!MACH_PORT_VALID(exceptionPort)) return;

    mach_port_type_t type = 0;
    kern_return_t kr = mach_port_type(mach_task_self_, exceptionPort, &type);
    if (kr == KERN_SUCCESS && (type & MACH_PORT_TYPE_SEND)) {
        kr = mach_port_mod_refs(mach_task_self_, exceptionPort, MACH_PORT_RIGHT_SEND, -1);
        if (kr != KERN_SUCCESS &&
            kr != KERN_INVALID_NAME &&
            kr != KERN_INVALID_RIGHT &&
            kr != KERN_INVALID_VALUE) {
            printf("[%s:%d] Failed to drop exception port send right 0x%x: %s (kr=%d)\n",
                   __FUNCTION__, __LINE__, exceptionPort, mach_error_string(kr), kr);
        }
    }

    kr = mach_port_destruct(mach_task_self_, exceptionPort, 0, 0);
    if (kr != KERN_SUCCESS && kr != KERN_INVALID_NAME)
        printf("[%s:%d] Failed to destroy exception port 0x%x: %s (kr=%d)\n",
               __FUNCTION__, __LINE__, exceptionPort, mach_error_string(kr), kr);
}

// ---- Round 56: exception reply-storm breaker (see Exception.h) --------------
#define EXC_REPLY_STORM_THRESHOLD 8
static _Atomic int g_exc_reply_storm = 0;
static _Atomic int g_exc_storm_logged = 0;
static __thread int t_exc_storm_bypass = 0;
static __thread uint64_t g_exc_last_sig = 0;   // per-replying-thread tracker
static __thread int g_exc_sig_repeat = 0;

bool exc_reply_storm_active(void)
{
    return atomic_load_explicit(&g_exc_reply_storm, memory_order_acquire) != 0;
}

void exc_reply_storm_reset(void)
{
    g_exc_last_sig = 0;
    g_exc_sig_repeat = 0;
    atomic_store_explicit(&g_exc_storm_logged, 0, memory_order_release);
    atomic_store_explicit(&g_exc_reply_storm, 0, memory_order_release);
}

void exc_reply_storm_bypass_begin(void) { t_exc_storm_bypass++; }
void exc_reply_storm_bypass_end(void) { if (t_exc_storm_bypass > 0) t_exc_storm_bypass--; }

static uint64_t exc_reply_signature(const ExceptionMessage *exc,
                                    const arm_thread_state64_internal *st)
{
    uint64_t h = 1469598103934665603ULL;
#define EXC_SIG_MIX(v) do { h ^= (uint64_t)(v); h *= 1099511628211ULL; } while (0)
    if (exc) {
        EXC_SIG_MIX(exc->exception);
        EXC_SIG_MIX(exc->codeFirst);
        EXC_SIG_MIX(exc->codeSecond);
    }
    if (st) {
        EXC_SIG_MIX(st->__pc);
        EXC_SIG_MIX(st->__lr);
        EXC_SIG_MIX(st->__fp);
        EXC_SIG_MIX(st->__x[0]);
    }
#undef EXC_SIG_MIX
    return h ? h : 1;
}

static void exc_note_reply(const ExceptionMessage *exc,
                           const arm_thread_state64_internal *st)
{
    uint64_t sig = exc_reply_signature(exc, st);
    if (sig == g_exc_last_sig) {
        g_exc_sig_repeat++;
    } else {
        g_exc_last_sig = sig;
        g_exc_sig_repeat = 1;
    }
    if (g_exc_sig_repeat < EXC_REPLY_STORM_THRESHOLD) return;
    // Same trap answered with the same state repeatedly: the thread is
    // re-faulting on every reply (guard never cleared / sentinel re-park
    // ping-pong). Latch and log ONCE; wait_exception then fails fast so the
    // owning wait loop unwinds into its failure/teardown path.
    atomic_store_explicit(&g_exc_reply_storm, 1, memory_order_release);
    int prev = atomic_exchange_explicit(&g_exc_storm_logged, 1,
                                        memory_order_acq_rel);
    if (prev == 0) {
        printf("[RemoteCall] [RC] REPLY STORM: the same exception was answered "
               "with the same state %d times in a row (exc=%u code=%#llx/%#llx "
               "pc=%#llx lr=%#llx x0=%#llx) — the trapped thread is re-faulting "
               "on every reply (guard state never cleared / sentinel ping-pong). "
               "Stopping replies and unwinding the session; if the UI reports "
               "'already running' or a tool fails, restart Penumbra.\n",
               g_exc_sig_repeat,
               exc ? (unsigned)exc->exception : 0u,
               exc ? (unsigned long long)exc->codeFirst : 0ULL,
               exc ? (unsigned long long)exc->codeSecond : 0ULL,
               st ? (unsigned long long)st->__pc : 0ULL,
               st ? (unsigned long long)st->__lr : 0ULL,
               st ? (unsigned long long)st->__x[0] : 0ULL);
        log_user("[WARN] Injection reply loop detected on SpringBoard — "
                 "session aborted; restart Penumbra before using tools again.\n");
    }
}

bool wait_exception(mach_port_t exceptionPort, ExceptionMessage *excBuffer, int timeout, bool debug) {
    if (atomic_load_explicit(&g_exc_reply_storm, memory_order_acquire) &&
        t_exc_storm_bypass == 0)
        return false;   // Round 56: storm latched — unwind every wait loop
    kern_return_t kr = mach_msg(&excBuffer->Head, MACH_RCV_MSG | MACH_RCV_TIMEOUT, 0, EXCEPTION_MSG_SIZE, exceptionPort, timeout, MACH_PORT_NULL);
    
    if(kr != KERN_SUCCESS)  return false;

    return true;
}

void reply_with_state(ExceptionMessage *exc, arm_thread_state64_internal *state)
{
    uint8_t replyBuf[EXCEPTION_REPLY_SIZE];
    memset(replyBuf, 0, sizeof(replyBuf));
    ExceptionReply *reply = (ExceptionReply *)replyBuf;

    reply->Head.msgh_bits        = MACH_MSGH_BITS(MACH_MSG_TYPE_MOVE_SEND_ONCE, 0);
    reply->Head.msgh_size        = EXCEPTION_REPLY_SIZE;
    reply->Head.msgh_remote_port = exc->Head.msgh_remote_port;
    reply->Head.msgh_local_port  = MACH_PORT_NULL;
    reply->Head.msgh_id          = exc->Head.msgh_id + 100;
    reply->NDR                   = exc->NDR;
    reply->RetCode               = 0;
    reply->flavor                = ARM_THREAD_STATE64;
    reply->new_stateCnt          = ARM_THREAD_STATE64_COUNT;
    memcpy(&reply->threadState, state, sizeof(arm_thread_state64_t));

    kern_return_t kr = mach_msg((mach_msg_header_t *)replyBuf,
                                MACH_SEND_MSG,
                                EXCEPTION_REPLY_SIZE, 0,
                                MACH_PORT_NULL,
                                MACH_MSG_TIMEOUT_NONE,
                                MACH_PORT_NULL);
    if (kr != KERN_SUCCESS) {
        printf("[%s:%d] reply_with_state failed: %s\n", __FUNCTION__, __LINE__, mach_error_string(kr));
        return;
    }
    exc_note_reply(exc, state);
}

// (Round 24, reviewer note E1: reply_exc_failure was REMOVED — verified dead
// code. It had zero call sites anywhere in the tree: the round-17 crash-reply
// path it served was superseded by the excport gate and the park/re-park
// protocol, which answer every trap explicitly.)
