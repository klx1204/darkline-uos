/* UOS 20 ships glibc 2.28; glibc only added gettid(2) in 2.30. Rust 1.99's std and
 * rune-host reference gettid, so link this wrapper into the binaries instead. The
 * symbol is hidden so it does not leak into the executable's dynamic symbol table. */
#include <sys/syscall.h>
#include <unistd.h>

__attribute__((visibility("hidden"))) pid_t gettid(void) {
    return (pid_t)syscall(SYS_gettid);
}
