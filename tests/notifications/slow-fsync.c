/* SPDX-License-Identifier: GPL-2.0-or-later
 * LD_PRELOAD for test_server.py: a disk so busy that fsync outlasts the
 * test's 5 s D-Bus timeout, so a server that waits for it fails. */
#include <unistd.h>

int
fsync(int fd)
{
    (void)fd;
    sleep(6);
    return 0;
}

int
fdatasync(int fd)
{
    return fsync(fd);
}
