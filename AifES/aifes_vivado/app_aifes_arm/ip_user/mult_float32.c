

/***************************** Include Files *******************************/
#include "mult_float32.h"
#include <string.h>
/************************** Function Definitions ***************************/
u32 MULT_FLOAT32_FloatToByte(float val){
    u32 bytes;
    memcpy(&bytes, &val, sizeof(bytes));
    return bytes;
}

float MULT_FLOAT32_ByteToFloat(u32 val){
    float f;
    memcpy(&f, &val, sizeof(f));
    return f;
}

void MULT_FLOAT32_ResetAcc(u32 ADDR){
    MULT_FLOAT32_mWriteReg(ADDR, MULT_FLOAT32_ACC_OFFSET, 0U);     /* 0x00000000 = 0.0f */
}

void MULT_FLOAT32_Mac(u32 ADDR, float a, float b){
    MULT_FLOAT32_mWriteReg(ADDR, MULT_FLOAT32_A_OFFSET, MULT_FLOAT32_FloatToByte(a));
    MULT_FLOAT32_mWriteReg(ADDR, MULT_FLOAT32_B_OFFSET, MULT_FLOAT32_FloatToByte(b));   /* lance ACC += a*b */
}

float MULT_FLOAT32_ReadAcc(u32 ADDR){
    return MULT_FLOAT32_ByteToFloat(MULT_FLOAT32_mReadReg(ADDR, MULT_FLOAT32_ACC_OFFSET));
}

u32 MULT_FLOAT32_GetMacCount(u32 ADDR){
    return MULT_FLOAT32_mReadReg(ADDR, MULT_FLOAT32_STATUS_OFFSET) >> 16;
}

float MULT_FLOAT32_Dot(u32 ADDR, const float *a, u32 stride_a,
                       const float *b, u32 stride_b, u32 n){
    MULT_FLOAT32_ResetAcc(ADDR);
    for (u32 k = 0; k < n; k++) {
        MULT_FLOAT32_Mac(ADDR, a[k * stride_a], b[k * stride_b]);
    }
    return MULT_FLOAT32_ReadAcc(ADDR);
}

float MULT_FLOAT32_Multiply(u32 ADDR, float a, float b){
    /* ACC = 0 puis ACC += a*b  =>  ACC = a*b */
    MULT_FLOAT32_ResetAcc(ADDR);
    MULT_FLOAT32_Mac(ADDR, a, b);
    return MULT_FLOAT32_ReadAcc(ADDR);
}

XStatus MULT_FLOAT32_SelfTestMac(u32 ADDR){
    /* 3.0 * -2.5 + 2.0 * 4.0 = 0.5 (exact en float) */
    MULT_FLOAT32_ResetAcc(ADDR);
    MULT_FLOAT32_Mac(ADDR, 3.0f, -2.5f);
    MULT_FLOAT32_Mac(ADDR, 2.0f, 4.0f);
    if (MULT_FLOAT32_ReadAcc(ADDR) != 0.5f)     return XST_FAILURE;
    if (MULT_FLOAT32_GetMacCount(ADDR) != 2U)   return XST_FAILURE;
    if (MULT_FLOAT32_Multiply(ADDR, 1.5f, -4.0f) != -6.0f) return XST_FAILURE;
    return XST_SUCCESS;
}