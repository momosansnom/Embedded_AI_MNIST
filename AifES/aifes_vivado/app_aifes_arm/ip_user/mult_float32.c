

/***************************** Include Files *******************************/
#include "mult_float32.h"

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

void MULT_FLOAT32_Writevalues(u32 ADDR, float a,float b){
    MULT_FLOAT32_mWriteReg(ADDR, MULT_FLOAT32_S00_AXI_SLV_REG0_OFFSET, MULT_FLOAT32_FloatToByte(a));
    MULT_FLOAT32_mWriteReg(ADDR, MULT_FLOAT32_S00_AXI_SLV_REG1_OFFSET, MULT_FLOAT32_FloatToByte(b));
}

float MULT_FLOAT32_ReadValue(u32 ADDR){
    return MULT_FLOAT32_ByteToFloat(MULT_FLOAT32_mReadReg(ADDR, MULT_FLOAT32_S00_AXI_SLV_REG2_OFFSET));
}

float MULT_FLOAT32_Multiply(u32 ADDR, float a,float b){
    MULT_FLOAT32_Writevalues(ADDR,a,b);
    // INSERER ATTENTE
    while((MULT_FLOAT32_mReadReg(ADDR, MULT_FLOAT32_S00_AXI_SLV_REG3_OFFSET) & 0x01) == 0);
    return MULT_FLOAT32_ReadValue(ADDR);   
}