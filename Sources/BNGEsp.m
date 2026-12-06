#import "BNGCore.h"

static void *gFind, *gTr, *gPos, *gW2s, *gTypeObj;
static UIView *gLayer;
static BOOL gReady;

void BNGEspAttach(UIView *layer) { gLayer = layer; }

void BNGEspConfigure(void *findType, void *getTransform, void *getPosition,
                     void *worldToScreen, void *typeObject) {
    gFind = findType;
    gTr = getTransform;
    gPos = getPosition;
    gW2s = worldToScreen;
    gTypeObj = typeObject;
    gReady = (gFind && gTr && gPos && gW2s && gTypeObj);
}

static void esp_clear(void) {
    if (!gLayer) return;
    for (UIView *v in gLayer.subviews) [v removeFromSuperview];
}

void BNGEspTick(void) {
    if (!gReady || !gLayer) return;

    @autoreleasepool {
        void *cam = BNGCam();
        if (!cam) { esp_clear(); return; }

        void *arr = ((void *(*)(void *))gFind)(gTypeObj);
        if (!arr) { esp_clear(); return; }

        uint32_t len = *(uint32_t *)((uint8_t *)arr + 24);
        if (len == 0 || len > 128) { esp_clear(); return; }

        CGSize sz = gLayer.bounds.size;
        if (sz.width < 1 || sz.height < 1) return;

        NSMutableArray<NSValue *> *boxes = [NSMutableArray arrayWithCapacity:len];

        for (uint32_t i = 0; i < len; i++) {
            void *obj = *(void **)((uint8_t *)arr + 32 + (size_t)i * 8);
            if (!obj) continue;

            void *tr = ((void *(*)(void *))gTr)(obj);
            if (!tr) continue;

            BNGVec3 wp = ((BNGVec3 (*)(void *))gPos)(tr);
            if (isnan(wp.x) || isnan(wp.y) || isnan(wp.z)) continue;

            BNGVec3 sp = ((BNGVec3 (*)(void *, BNGVec3))gW2s)(cam, wp);
            if (sp.z <= 0.1f) continue;
            if (isnan(sp.x) || isnan(sp.y)) continue;

            CGFloat x = sp.x;
            CGFloat y = sz.height - sp.y;
            if (x < -160 || x > sz.width + 160) continue;
            if (y < -160 || y > sz.height + 160) continue;

            [boxes addObject:[NSValue valueWithCGRect:CGRectMake(x - 24, y - 70, 48, 96)]];
        }

        esp_clear();
        for (NSValue *nv in boxes) {
            CGRect r;
            [nv getValue:&r];
            UIView *b = [[UIView alloc] initWithFrame:r];
            b.backgroundColor = UIColor.clearColor;
            b.userInteractionEnabled = NO;
            b.layer.borderWidth = 1.2;
            b.layer.borderColor = [UIColor colorWithRed:0.30 green:1.0 blue:0.55 alpha:0.95].CGColor;
            [gLayer addSubview:b];
        }
    }
}
