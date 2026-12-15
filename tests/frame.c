#include <assert.h>
#include <string.h>
#include "../guest/tools/smartpro-frame.h"

int main(void)
{
    uint8_t frame[8];
    const uint8_t neutral[] = {0xff,0,0,8,0x66,8,0x66,0xfe};
    const uint8_t left[] = {0xff,0,4,6,0x66,10,0x66,0xfe};
    const uint8_t right[] = {0xff,0,16,10,0x66,6,0x66,0xfe};
    unsigned keys = 0x1004;
    controller_frame(frame, keys, 2150-512, 2150+512);
    assert(!memcmp(frame, left, 8));
    controller_frame(frame, keys >> 8, 2150+512, 2150-512);
    assert(!memcmp(frame, right, 8));
    controller_frame(frame, 0, 2150, 2150);
    assert(!memcmp(frame, neutral, 8));
    return 0;
}
