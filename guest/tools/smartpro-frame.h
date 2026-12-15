// SPDX-License-Identifier: GPL-2.0-only
#include <stdint.h>

static inline void controller_frame(uint8_t out[8], uint8_t buttons, uint16_t x, uint16_t y)
{
    out[0] = 0xff;
    out[1] = 0;
    out[2] = buttons;
    out[3] = x >> 8;
    out[4] = x;
    out[5] = y >> 8;
    out[6] = y;
    out[7] = 0xfe;
}
