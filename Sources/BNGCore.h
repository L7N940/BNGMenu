#import "BNGCore.h"
#import <dlfcn.h>
#import <mach/mach.h>
#import <pthread.h>
#import <stdarg.h>

/* ====================== عدّل الأسماء من هنا فقط ====================== */
/* شغّل Il2CppDumper على الـ binary واستبدل الأسماء بالأسماء الحقيقية. */

#define IMG_GAME   "Assembly-CSharp.dll"
#define IMG_UNITY  "UnityEngine.CoreModule.dll"

#define CLS_TIME   "Time"
#define FLD_TIMESCALE "timeScale"

#define CLS_CAMERA "Camera"
#define MTH_CAM_MAIN "get_main"
#define MTH_CAM_SET_FOV "set_fieldOfView"

/* ==================================================================== */

typedef void *BNGDomain, *BNGAssembly, *BNGImage, *BNGClass, *BNGMethod, *BNGField, *BNGType;

typedef BNGDomain (*fn_domain_get)(void);
typedef void      *(*fn_thread_attach)(BNGDomain);
typedef const BNGAssembly *(*fn_domain_assemblies)(BNGDomain, size_t *);
typedef BNGImage  (*fn_assembly_image)(BNGAssembly);
typedef const char *(*fn_image_name)(BNGImage);
typedef size_t    (*fn_image_class_count)(BNGImage);
typedef BNGClass  (*fn_image_class)(BNGImage, size_t);
typedef const char *(*fn_class_name)(BNGClass);
typedef BNGClass  (*fn_class_parent)(BNGClass);
typedef BNGMethod (*fn_class_methods)(BNGClass, void **);
typedef const char *(*fn_method_name)(BNGMethod);
typedef uint32_t  (*fn_method_param_count)(BNGMethod);
typedef const void *(*fn_method_param)(BNGMethod, uint32_t);
typedef const void *(*fn_method_return)(BNGMethod);
typedef uint32_t  (*fn_method_flags)(BNGMethod, uint32_t *);
typedef int       (*fn_type_type)(const void *);
typedef BNGField  (*fn_class_field)(BNGClass, const char *);
typedef void      (*fn_field_static_set)(BNGField, void *);
typedef BNGType   (*fn_class_type)(BNGClass);
typedef void      *(*fn_type_object)(const void *);

typedef struct {
    fn_domain_get domain_get;
    fn_thread_attach thread_attach;
    fn_domain_assemblies domain_assemblies;
    fn_assembly_image assembly_image;
    fn_image_name image_name;
    fn_image_class_count image_class_count;
    fn_image_class image_class;
    fn_class_name class_name;
    fn_class_parent class_parent;
    fn_class_methods class_methods;
    fn_method_name method_name;
    fn_method_param_count method_param_count;
    fn_method_param method_param;
    fn_method_return method_return;
    fn_method_flags method_flags;
    fn_type_type type_type;
    fn_class_field class_field;
    fn_field_static_set field_static_set;
    fn_class_type class_type;
    fn_type_object type_object;
} BNGIL;

static BNGIL gIL;
static void *gUnity;
static BOOL  gAttached;

BOOL gGod, gInfAmmo, gNoRecoil, gNoSpread, gInfBuild;
BOOL gSpeedOn, gFovOn, gEspOn;
float gSpeed = 2.0f, gFov = 100.0f;

static NSMutableArray<NSString *> *gDiag;
static NSString *gLogPath;
static BNGField gTimeScale;
static void *gCamMain, *gCamSetFov;
static void *gCamCached;

#define DIAG_LOCK()   pthread_mutex_lock(&gLock)
#define DIAG_UNLOCK() pthread_mutex_unlock(&gLock)
static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;

/* ------------------------------ log ------------------------------ */

static void bng_log(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[BNG] %@", s);
    if (!gLogPath) {
        gLogPath = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,
                     NSUserDomainMask, YES).firstObject
                     stringByAppendingPathComponent:@"BNGMenu.log"];
    }
    NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:gLogPath];
    if (!h) { [s writeToFile:gLogPath atomically:YES encoding:NSUTF8StringEncoding error:nil]; return; }
    [h seekToEndOfFile];
    [h writeData:[[s stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
    [h closeFile];
}

static void bng_diag(NSString *label, BOOL ok) {
    DIAG_LOCK();
    if (!gDiag) gDiag = [NSMutableArray array];
    [gDiag addObject:[NSString stringWithFormat:@"%@ %@", ok ? @"OK  " : @"MISS", label]];
    DIAG_UNLOCK();
    bng_log(@"%@ %@", ok ? @"OK  " : @"MISS", label);
}

NSString *BNGDiagReport(void) {
    DIAG_LOCK();
    NSString *r = gDiag ? [gDiag componentsJoinedByString:@"\n"] : @"(none)";
    DIAG_UNLOCK();
    return r;
}

int BNGDiagTotal(void) { DIAG_LOCK(); int n = (int)gDiag.count; DIAG_UNLOCK(); return n; }
int BNGDiagOK(void) {
    DIAG_LOCK(); int n = 0;
    for (NSString *s in gDiag) if ([s hasPrefix:@"OK"]) n++;
    DIAG_UNLOCK(); return n;
}

/* --------------------------- memory --------------------------- */

static BOOL bng_writable(void *addr, size_t len) {
    if (!addr) return NO;
    uintptr_t page = (uintptr_t)addr & ~(uintptr_t)(getpagesize() - 1);
    size_t span = ((uintptr_t)addr + len) - page;
    kern_return_t k = vm_protect(mach_task_self(), page, span, false,
                                 VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
    if (k == KERN_SUCCESS) return YES;
    return mprotect((void *)page, span, PROT_READ | PROT_WRITE) == 0;
}

/* --------------------------- resolve --------------------------- */

static void bng_resolve_symbols(void) {
    if (gUnity) return;
    gUnity = dlopen("@executable_path/Frameworks/UnityFramework.framework/UnityFramework",
                    RTLD_NOW | RTLD_NOLOAD);
    if (!gUnity) {
        for (uint32_t i = 0; i < _dyld_image_count(); i++) {
            const char *n = _dyld_get_image_name(i);
            if (n && strstr(n, "UnityFramework")) {
                gUnity = dlopen(n, RTLD_NOW | RTLD_NOLOAD);
                break;
            }
        }
    }
    if (!gUnity) return;

#define SYM(field, name) gIL.field = (void *)dlsym(gUnity, name)
    SYM(domain_get, "il2cpp_domain_get");
    SYM(thread_attach, "il2cpp_thread_attach");
    SYM(domain_assemblies, "il2cpp_domain_get_assemblies");
    SYM(assembly_image, "il2cpp_assembly_get_image");
    SYM(image_name, "il2cpp_image_get_name");
    SYM(image_class_count, "il2cpp_image_get_class_count");
    SYM(image_class, "il2cpp_image_get_class");
    SYM(class_name, "il2cpp_class_get_name");
    SYM(class_parent, "il2cpp_class_get_parent");
    SYM(class_methods, "il2cpp_class_get_methods");
    SYM(method_name, "il2cpp_method_get_name");
    SYM(method_param_count, "il2cpp_method_get_param_count");
    SYM(method_param, "il2cpp_method_get_param");
    SYM(method_return, "il2cpp_method_get_return_type");
    SYM(method_flags, "il2cpp_method_get_flags");
    SYM(type_type, "il2cpp_type_get_type");
    SYM(class_field, "il2cpp_class_get_field_from_name");
    SYM(field_static_set, "il2cpp_field_static_set_value");
    SYM(class_type, "il2cpp_class_get_type");
    SYM(type_object, "il2cpp_type_get_object");
#undef SYM
}

static BOOL bng_boot(void) {
    bng_resolve_symbols();
    if (!gIL.domain_get || !gIL.class_methods || !gIL.method_param_count) return NO;
    BNGDomain d = gIL.domain_get();
    if (!d) return NO;
    if (gIL.thread_attach && !gAttached) { gIL.thread_attach(d); gAttached = YES; }
    if (!gIL.domain_assemblies) return NO;
    size_t n = 0;
    gIL.domain_assemblies(d, &n);
    return n > 0;
}

static BNGClass bng_find_class(const char *image, const char *cls) {
    if (!gIL.domain_get || !gIL.domain_assemblies) return NULL;
    BNGDomain d = gIL.domain_get(); if (!d) return NULL;
    if (gIL.thread_attach) gIL.thread_attach(d);

    size_t n = 0;
    const BNGAssembly *a = gIL.domain_assemblies(d, &n);
    if (!a) return NULL;
    if (n > 8192) n = 8192;

    for (size_t i = 0; i < n; i++) {
        BNGImage img = gIL.assembly_image(a[i]); if (!img) continue;
        const char *in = gIL.image_name ? gIL.image_name(img) : NULL;
        if (image && in && strcmp(in, image) != 0) continue;
        size_t cc = gIL.image_class_count(img);
        if (cc > 500000) cc = 500000;
        for (size_t c = 0; c < cc; c++) {
            BNGClass k = gIL.image_class(img, c);
            if (!k || !gIL.class_name) continue;
            const char *kn = gIL.class_name(k);
            if (kn && strcmp(kn, cls) == 0) return k;
        }
    }
    return NULL;
}

static BNGMethod bng_find_method(const char *image, const char *cls, const char *mth,
                                 int argc, int t0, BOOL needVoid) {
    BNGClass root = bng_find_class(image, cls);
    if (!root) return NULL;

    int depth = 0;
    for (BNGClass k = root; k && depth < 32; k = gIL.class_parent ? gIL.class_parent(k) : NULL, depth++) {
        if (k != root && gIL.class_name) {
            const char *kn = gIL.class_name(k);
            if (kn && strcmp(kn, cls) == 0) break; /* تجنب التكرار */
        }
        void *it = NULL;
        BNGMethod m;
        int guard = 0;
        while ((m = gIL.class_methods(k, &it)) && guard++ < 30000) {
            const char *mn = gIL.method_name ? gIL.method_name(m) : NULL;
            if (!mn || strcmp(mn, mth) != 0) continue;
            if ((int)gIL.method_param_count(m) != argc) continue;
            if (gIL.method_flags) {
                uint32_t f = 0; gIL.method_flags(m, &f);
                if (f & 0x0010) continue; /* static */
            }
            if (needVoid && gIL.method_return && gIL.type_type) {
                const void *rt = gIL.method_return(m);
                if (!rt || gIL.type_type(rt) != 0x01) continue; /* VOID */
            }
            if (t0 > 0 && gIL.method_param && gIL.type_type) {
                const void *p0 = gIL.method_param(m, 0);
                if (!p0 || gIL.type_type(p0) != t0) continue;
            }
            return m;
        }
    }
    return NULL;
}

static BOOL bng_install(NSString *label, const char *cls, const char *mth,
                        int argc, int t0, void *repl, void **orig) {
    @try {
        BNGMethod m = bng_find_method(IMG_GAME, cls, mth, argc, t0, YES);
        if (!m) { bng_diag(label, NO); return NO; }
        void **slot = (void **)m;
        if (!bng_writable(slot, sizeof(void *))) { bng_diag(label, NO); return NO; }
        void *old = *slot;
        if (!old) { bng_diag(label, NO); return NO; }
        *slot = repl;
        if (orig) *orig = old;
        bng_diag(label, YES);
        return YES;
    } @catch (NSException *e) { bng_diag(label, NO); return NO; }
}

/* ---------------------------- hooks ---------------------------- */

static void (*o_dmg)(void *, float);
static void h_dmg(void *s, float a) { if (gGod) a = 0.0f; if (o_dmg) o_dmg(s, a); }

static void (*o_ammo)(void *, int);
static void h_ammo(void *s, int a) { if (gInfAmmo) a = 0; if (o_ammo) o_ammo(s, a); }

static void (*o_rec)(void *, float);
static void h_rec(void *s, float a) { if (gNoRecoil) a = 0.0f; if (o_rec) o_rec(s, a); }

static void (*o_spr)(void *, float);
static void h_spr(void *s, float a) { if (gNoSpread) a = 0.0f; if (o_spr) o_spr(s, a); }

static void (*o_res)(void *, int);
static void h_res(void *s, int a) { if (gInfBuild) a = 0; if (o_res) o_res(s, a); }

/* --------------------------- install --------------------------- */

static void bng_install_all(void) {
    struct { const char *cls; const char *mth; void *repl; void **orig; NSString *label; } t[] = {
        {"Player",          "TakeDamage",     (void *)h_dmg,  (void **)&o_dmg,  @"God mode (Player.TakeDamage)"},
        {"PlayerHealth",    "TakeDamage",     (void *)h_dmg,  (void **)&o_dmg,  @"God mode (PlayerHealth.TakeDamage)"},
        {"Health",          "TakeDamage",     (void *)h_dmg,  (void **)&o_dmg,  @"God mode (Health.TakeDamage)"},
        {"Weapon",          "ConsumeAmmo",    (void *)h_ammo, (void **)&o_ammo, @"Infinite ammo (Weapon.ConsumeAmmo)"},
        {"WeaponController","ConsumeAmmo",    (void *)h_ammo, (void **)&o_ammo, @"Infinite ammo (WeaponController)"},
        {"Weapon",          "AddRecoil",      (void *)h_rec,  (void **)&o_rec,  @"No recoil (Weapon.AddRecoil)"},
        {"Weapon",          "AddSpread",      (void *)h_spr,  (void **)&o_spr,  @"No spread (Weapon.AddSpread)"},
        {"BuildSystem",     "ConsumeResource",(void *)h_res,  (void **)&o_res,  @"Infinite build (BuildSystem)"},
        {"Builder",         "ConsumeResource",(void *)h_res,  (void **)&o_res,  @"Infinite build (Builder)"},
    };
    int n = (int)(sizeof(t) / sizeof(t[0]));
    for (int i = 0; i < n; i++) {
        if (t[i].orig && *t[i].orig) continue; /* مثبت مسبقًا */
        bng_install(t[i].label, t[i].cls, t[i].mth, 1, 0x0C, t[i].repl, t[i].orig);
    }

    /* timeScale */
    BNGClass tk = bng_find_class(IMG_UNITY, CLS_TIME);
    if (tk && gIL.class_field) gTimeScale = gIL.class_field(tk, FLD_TIMESCALE);
    bng_diag(@"Speed (Time.timeScale)", gTimeScale != NULL);

    /* camera */
    BNGClass ck = bng_find_class(IMG_UNITY, CLS_CAMERA);
    if (ck && gIL.class_methods) {
        void *it = NULL; BNGMethod m;
        while ((m = gIL.class_methods(ck, &it))) {
            const char *mn = gIL.method_name ? gIL.method_name(m) : NULL;
            if (!mn) continue;
            if (!gCamMain && strcmp(mn, MTH_CAM_MAIN) == 0) { gCamMain = m; continue; }
            if (!gCamSetFov && strcmp(mn, MTH_CAM_SET_FOV) == 0) { gCamSetFov = m; continue; }
        }
    }
    bng_diag(@"FOV (Camera)", gCamMain && gCamSetFov);

    bng_log(@"install pass done: %d/%d", BNGDiagOK(), BNGDiagTotal());
}

/* --------------------------- features --------------------------- */

void *BNGCam(void) {
    if (gCamCached) return gCamCached;
    if (!gCamMain) return NULL;
    gCamCached = ((void *(*)(void))gCamMain)();
    return gCamCached;
}

void BNGApplySpeed(void) {
    if (!gTimeScale || !gIL.field_static_set) return;
    float v = gSpeedOn ? gSpeed : 1.0f;
    gIL.field_static_set(gTimeScale, &v);
}

void BNGApplyFov(void) {
    if (!gCamSetFov) return;
    void *c = BNGCam(); if (!c) return;
    float v = gFovOn ? gFov : 60.0f;
    ((void (*)(void *, float))gCamSetFov)(c, v);
}

/* ----------------------------- start ----------------------------- */

static void bng_timers(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            BNGApplySpeed(); BNGApplyFov();
        }];
        [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
            if (gEspOn) BNGEspTick();
        }];
    });
}

void BNGCoreStart(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        for (int i = 0; i < 40; i++) {
            @autoreleasepool {
                @try { if (bng_boot()) { bng_install_all(); bng_timers(); return; } }
                @catch (NSException *e) { bng_log(@"boot: %@", e.reason); }
            }
            usleep(1500000);
        }
        bng_log(@"gave up");
    });
}
