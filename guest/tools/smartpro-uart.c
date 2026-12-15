// SPDX-License-Identifier: GPL-2.0-only
// Feed the stock TG5040 input daemon through raw pseudo-terminals.
#define _GNU_SOURCE
#include <errno.h>
#include <poll.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <termios.h>
#include <unistd.h>
#include "smartpro-frame.h"

#ifndef CONTROLLER_DIR
#define CONTROLLER_DIR "/dev"
#endif
#ifndef PAD_PATH
#define PAD_PATH "/sys/module/brick_hw/parameters/pad"
#endif

static int controller(const char *path)
{
    int master = posix_openpt(O_RDWR | O_NOCTTY | O_NONBLOCK);
    if (master < 0 || grantpt(master) || unlockpt(master))
        return -1;
    char *name = ptsname(master);
    if (!name)
        return -1;
    int slave = open(name, O_RDWR | O_NOCTTY);
    struct termios t;
    if (slave < 0 || tcgetattr(slave, &t))
        return -1;
    cfmakeraw(&t);
    if (tcsetattr(slave, TCSANOW, &t) || symlink(name, path))
        return -1;
    close(slave);
    return master;
}

int main(void)
{
    int left = controller(CONTROLLER_DIR "/ttyS4");
    int right = controller(CONTROLLER_DIR "/ttyS3");
    if (left < 0 || right < 0) {
        perror("smartpro-uart: create controller PTYs");
        return 1;
    }
    int pad = open(PAD_PATH, O_RDONLY);
    if (pad < 0) {
        perror("smartpro-uart: pad");
        return 1;
    }
    for (;;) {
        char buf[96];
        unsigned keys, lx, ly, rx, ry;
        ssize_t n = pread(pad, buf, sizeof(buf)-1, 0);
        if (n <= 0)
            return 1;
        buf[n] = 0;
        if (sscanf(buf, "%u %u %u %u %u", &keys, &lx, &ly, &rx, &ry) != 5)
            return 1;
        uint8_t frame[8];
        // No reader until inputd starts. Avoid queuing stale input on restart.
        int ports[] = {left, right};
        for (int i = 0; i < 2; ++i) {
            struct pollfd p = {ports[i], POLLOUT, 0};
            if (poll(&p, 1, 0) <= 0 || (p.revents & POLLHUP) || !(p.revents & POLLOUT))
                continue;
            controller_frame(frame, keys >> (i*8), i ? rx : lx, i ? ry : ly);
            if (write(ports[i], frame, sizeof(frame)) < 0 && errno != EAGAIN && errno != EIO)
                perror("smartpro-uart: write");
        }
        usleep(16000);
    }
}
