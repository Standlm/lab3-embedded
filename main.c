#include "xil_printf.h"
#include "xil_io.h"
#include "xparameters.h"
#include "sleep.h"
#include "xtime_l.h"
#include <math.h>

#define AXI_BASE XPAR_AXIL_REGS_0_BASEADDR

#define CONTROL_ADDR (AXI_BASE + 0x00)
#define STATUS_ADDR  (AXI_BASE + 0x04)
#define TRIALS_ADDR  (AXI_BASE + 0x08)
#define OVER_ADDR    (AXI_BASE + 0x0C)

#define RUN_MASK 0x01U
#define REQ_MASK 0x02U
#define ACK_MASK 0x01U

static u32 control = 0;

static int snapshot(u32 *trials, u32 *over)
{
    control ^= REQ_MASK;
    Xil_Out32(CONTROL_ADDR, control);

    u32 expected = (control & REQ_MASK) >> 1;

    XTime start, now;
    XTime_GetTime(&start);

    while ((Xil_In32(STATUS_ADDR) & ACK_MASK) != expected) {
        XTime_GetTime(&now);

        if (now - start >= COUNTS_PER_SECOND) {
            xil_printf("ERROR: Snapshot timeout\r\n");
            return -1;
        }
    }

    *trials = Xil_In32(TRIALS_ADDR);
    *over = Xil_In32(OVER_ADDR);

    return 0;
}

// Print six decimal places without printf floating point.
static void print_fixed(double value)
{
    u64 scaled = (u64)(value * 1000000.0 + 0.5);

    u32 whole = (u32)(scaled / 1000000);
    u32 fraction = (u32)(scaled % 1000000);

    xil_printf("%u.", whole);

    for (u32 divisor = 100000; divisor > 0; divisor /= 10)
        xil_printf("%u", (fraction / divisor) % 10);
}

int main(void)
{
    u32 t0, o0, t1, o1;
    u32 seconds = 0;

    double sum = 0.0;
    double sum_sq = 0.0;

    XTime next, now;

    xil_printf("Monte Carlo Pi experiment\r\n");

    // Preserve the current acknowledgment state.
    control = (Xil_In32(STATUS_ADDR) & ACK_MASK) << 1;

    // Stop and reset the Monte Carlo counters.
    Xil_Out32(CONTROL_ADDR, control);
    usleep(2000);

    // Verify that stopped counters are zero.
    if (snapshot(&t0, &o0) != 0)
        return 1;

    xil_printf("Stopped: trials=%u over=%u\r\n", t0, o0);

    if (t0 != 0 || o0 != 0) {
        xil_printf("ERROR: Counters did not reset\r\n");
        return 1;
    }

    // Start the experiment.
    control |= RUN_MASK;
    Xil_Out32(CONTROL_ADDR, control);

    if (snapshot(&t0, &o0) != 0)
        return 1;

    XTime_GetTime(&next);

    while (1) {

        // Maintain fixed one-second deadlines.
        next += COUNTS_PER_SECOND;

        do {
            XTime_GetTime(&now);
        } while (now < next);

        if (snapshot(&t1, &o1) != 0)
            return 1;

        seconds++;

        u32 dt = t1 - t0;
        u32 d_over = o1 - o0;

        if (dt == 0 || t1 == 0 || d_over > dt || o1 > t1) {
            xil_printf("ERROR: Invalid counters\r\n");
            return 1;
        }

        // One-second estimate.
        double pi_k = 4.0 * (dt - d_over) / dt;

        // Cumulative estimate.
        double p = (double)(t1 - o1) / t1;
        double pi = 4.0 * p;

        // Theoretical standard deviation.
        double sigma = 4.0 * sqrt(p * (1.0 - p) / t1);

        // Running statistics.
        sum += pi_k;
        sum_sq += pi_k * pi_k;

        double mean = sum / seconds;
        double sd = 0.0;

        if (seconds > 1) {
            double variance =
                (sum_sq - sum * sum / seconds)
                / (seconds - 1);

            if (variance > 0.0)
                sd = sqrt(variance);
        }

        xil_printf("%u s trials %u over %u pi ",
                   seconds, t1, o1);

        print_fixed(pi);

        xil_printf(" +- ");
        print_fixed(sigma);

        xil_printf(" 1s ");
        print_fixed(pi_k);

        xil_printf(" mean ");
        print_fixed(mean);

        xil_printf(" sd ");
        print_fixed(sd);

        xil_printf("\r\n");

        t0 = t1;
        o0 = o1;
    }

    return 0;
}
