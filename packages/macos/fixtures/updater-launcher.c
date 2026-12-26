// An app's own executable that starts Craft's host as a helper beside it, as an agent launcher
// does: it holds the app's single-instance lock, outlives the host by a moment, and closes at once
// when another copy holds the lock. DRIVER is the test driver's directory.
#include <fcntl.h>
#include <libgen.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/file.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
static pid_t host;
static void stop(int number) { if (host > 0) kill(host, number); }

int main(int argc, char **argv) {
  FILE *starts = fopen(DRIVER "/launcher-starts", "a");
  if (starts) { fprintf(starts, "%d\n", argc - 1); fclose(starts); }
  int lock = open(DRIVER "/launcher.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0600);
  if (lock < 0 || flock(lock, LOCK_EX | LOCK_NB) != 0) return 0;

  char executable[PATH_MAX], helper[PATH_MAX];
  uint32_t size = sizeof executable;
  if (_NSGetExecutablePath(executable, &size) != 0) return 1;
  snprintf(helper, sizeof helper, "%s/craft-runtime", dirname(executable));
  char *arguments[] = { helper, "--test-dir", DRIVER, NULL };
  if (posix_spawn(&host, helper, NULL, NULL, arguments, environ) != 0) return 1;
  signal(SIGTERM, stop);
  int status = 0;
  while (waitpid(host, &status, 0) < 0) {}
  usleep(1500000);
  return WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
