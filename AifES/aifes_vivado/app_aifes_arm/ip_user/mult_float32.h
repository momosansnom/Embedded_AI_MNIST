
#ifndef MULT_FLOAT32_H
#define MULT_FLOAT32_H


/****************** Include Files ********************/
#include "xil_types.h"
#include "xstatus.h"
#include "xil_io.h"

#define MULT_FLOAT32_S00_AXI_SLV_REG0_OFFSET 0
#define MULT_FLOAT32_S00_AXI_SLV_REG1_OFFSET 4
#define MULT_FLOAT32_S00_AXI_SLV_REG2_OFFSET 8
#define MULT_FLOAT32_S00_AXI_SLV_REG3_OFFSET 12

#define MULT_FLOAT32_A_OFFSET       MULT_FLOAT32_S00_AXI_SLV_REG0_OFFSET  /* operande A                      */
#define MULT_FLOAT32_B_OFFSET       MULT_FLOAT32_S00_AXI_SLV_REG1_OFFSET  /* ecriture => ACC += A*B          */
#define MULT_FLOAT32_ACC_OFFSET     MULT_FLOAT32_S00_AXI_SLV_REG2_OFFSET  /* RW, ecrire 0 = remise a zero    */
#define MULT_FLOAT32_STATUS_OFFSET  MULT_FLOAT32_S00_AXI_SLV_REG3_OFFSET  /* bit0 = BUSY, [31:16] = nb MAC   */

#define MULT_FLOAT32_STATUS_BUSY    0x1U

/**************************** Type Definitions *****************************/
/**
 *
 * Write a value to a MULT_FLOAT32 register. A 32 bit write is performed.
 * If the component is implemented in a smaller width, only the least
 * significant data is written.
 *
 * @param   BaseAddress is the base address of the MULT_FLOAT32device.
 * @param   RegOffset is the register offset from the base to write to.
 * @param   Data is the data written to the register.
 *
 * @return  None.
 *
 * @note
 * C-style signature:
 * 	void MULT_FLOAT32_mWriteReg(u32 BaseAddress, unsigned RegOffset, u32 Data)
 *
 */
#define MULT_FLOAT32_mWriteReg(BaseAddress, RegOffset, Data) \
  	Xil_Out32((BaseAddress) + (RegOffset), (u32)(Data))

/**
 *
 * Read a value from a MULT_FLOAT32 register. A 32 bit read is performed.
 * If the component is implemented in a smaller width, only the least
 * significant data is read from the register. The most significant data
 * will be read as 0.
 *
 * @param   BaseAddress is the base address of the MULT_FLOAT32 device.
 * @param   RegOffset is the register offset from the base to write to.
 *
 * @return  Data is the data from the register.
 *
 * @note
 * C-style signature:
 * 	u32 MULT_FLOAT32_mReadReg(u32 BaseAddress, unsigned RegOffset)
 *
 */
#define MULT_FLOAT32_mReadReg(BaseAddress, RegOffset) \
    Xil_In32((BaseAddress) + (RegOffset))



/************************** Function Prototypes ****************************/
/**
 *
 * Run a self-test on the driver/device. Note this may be a destructive test if
 * resets of the device are performed.
 *
 * If the hardware system is not built correctly, this function may never
 * return to the caller.
 *
 * @param   baseaddr_p is the base address of the MULT_FLOAT32 instance to be worked on.
 *
 * @return
 *
 *    - XST_SUCCESS   if all self-test code passed
 *    - XST_FAILURE   if any self-test code failed
 *
 * @note    Caching must be turned off for this function to work.
 * @note    Self test may fail if data memory and device are not on the same bus.
 *
 */
XStatus MULT_FLOAT32_Reg_SelfTest(void * baseaddr_p);

u32 MULT_FLOAT32_FloatToByte(float val);

float MULT_FLOAT32_ByteToFloat(u32 val);

void  MULT_FLOAT32_ResetAcc(u32 ADDR);                 /* ACC = 0.0f                     */
void  MULT_FLOAT32_Mac(u32 ADDR, float a, float b);    /* ACC += a*b (n'attend pas)      */
float MULT_FLOAT32_ReadAcc(u32 ADDR);                  /* lit ACC (attend la fin du MAC) */
u32   MULT_FLOAT32_GetMacCount(u32 ADDR);              /* nb de MAC depuis la RAZ        */

float MULT_FLOAT32_Dot(u32 ADDR, const float *a, u32 stride_a, const float *b, u32 stride_b, u32 n);

float MULT_FLOAT32_Multiply(u32 ADDR, float a, float b);

XStatus MULT_FLOAT32_SelfTestMac(u32 ADDR);

#endif // MULT_FLOAT32_H
