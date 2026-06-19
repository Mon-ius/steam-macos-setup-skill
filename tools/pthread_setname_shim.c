/* pthread_setname_shim.c
 *
 * Neutralize the libsystem_pthread `pthread_setname_np` NULL-deref that crashes
 * freshly-spawned threads under our x86_64 Wine 11 running on Rosetta 2.
 *
 * Root cause: when a Windows app calls SetThreadDescription, Wine's
 * ntdll/unix/thread.c routes it to the macOS pthread_setname_np(name). Under
 * Wine-on-Rosetta the calling thread's TSD/self does not match what Apple's
 * pthread_setname_np expects, so it dereferences NULL at
 * libsystem_pthread`pthread_setname_np+51 (page fault, read @ 0x0) and the whole
 * thread (and the process) dies. This hit BOTH Chromium's GPU process (Steam CEF)
 * and Unity game worker threads -- anything that names its threads.
 *
 * Fix: interpose pthread_setname_np with a no-op. Thread names are purely
 * cosmetic (debugger / Activity Monitor / crash logs); discarding them has zero
 * functional effect and removes the crash for every caller in the process --
 * Wine, the game, D3DMetal, and the dlopen'd frameworks -- in one shot.
 *
 * Build (x86_64, to match the Rosetta Wine stack):
 *   clang -arch x86_64 -O2 -dynamiclib -o libpthread_setname_shim.dylib pthread_setname_shim.c
 * Use:
 *   DYLD_INSERT_LIBRARIES=/abs/path/libpthread_setname_shim.dylib  (propagates to wine children)
 */
#include <pthread.h>

/* macOS variant takes only the name (operates on the current thread). */
static int shim_pthread_setname_np(const char *name)
{
    (void)name;
    return 0;
}

__attribute__((used))
static struct { const void *replacement; const void *replacee; }
interposers[] __attribute__((section("__DATA,__interpose"))) = {
    { (const void *)shim_pthread_setname_np, (const void *)pthread_setname_np },
};
