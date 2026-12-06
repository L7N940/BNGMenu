#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <stdint.h>
#import <stddef.h>

typedef struct { float x, y, z; } BNGVec3;
typedef struct { float x, y, z, w; } BNGVec4;

extern void *gUnity;

extern BOOL gGod, gInfAmmo, gNoRecoil, gNoSpread, gInfBuild;
extern BOOL gSpeedOn, gFovOn, gEspOn;
extern float gSpeed, gFov;

void BNGCoreStart(void);
NSString *BNGDiagReport(void);
int  BNGDiagOK(void);
int  BNGDiagTotal(void);

void BNGApplySpeed(void);
void BNGApplyFov(void);
void *BNGCam(void);

void BNGEspAttach(UIView *layer);
void BNGEspTick(void);
void BNGEspConfigure(void *findType, void *getTransform,
                     void *getPosition, void *worldToScreen, void *typeObject);
