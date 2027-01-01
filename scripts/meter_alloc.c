/* Counts the main thread's memory allocations for scripts/benchmark-routes.py --allocations.
 * Loaded with LD_PRELOAD into the benchmark's own engine process, never shipped. The running
 * total lies in the file named by REDLINE_BENCH_ALLOC, where scripts/meter.gd reads it. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <unistd.h>

static uint64_t spare[2];
static uint64_t *total = spare; /* calls, bytes */
static __thread int main_thread = -1;
extern void *__libc_malloc(size_t);
extern void *__libc_calloc(size_t, size_t);
extern void *__libc_realloc(void *, size_t);

__attribute__((constructor)) static void open_total(void) {
	const char *path = getenv("REDLINE_BENCH_ALLOC");
	int file = path ? open(path, O_RDWR) : -1;
	if (file < 0) return;
	void *page = mmap(0, 16, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0);
	if (page != MAP_FAILED) total = page;
	close(file);
}

static void count(size_t size) {
	if (main_thread < 0) main_thread = syscall(SYS_gettid) == getpid();
	if (main_thread) {
		total[0]++;
		total[1] += size;
	}
}

void *malloc(size_t size) { count(size); return __libc_malloc(size); }
void *calloc(size_t n, size_t size) { count(n * size); return __libc_calloc(n, size); }
void *realloc(void *old, size_t size) { count(size); return __libc_realloc(old, size); }
