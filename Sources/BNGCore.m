#import "BNGCore.h"
#import <dlfcn.h>
#import <mach/mach.h>
#import <mach-o/dyld.h>
#import <pthread.h>
#import <stdarg.h>
#import <string.h>
#import <unistd.h>

/* ===== عدّل الأسماء هنا فقط بعد Il2CppDumper ===== */
#define IMG_GAME   "Assembly-CSharp.dll"
#define IMG_UNITY  "UnityEngine.CoreModule.dll"

/* أنواع il2cpp */
#define T_VOID 0x01
#define T_I4   0x08
#define T_R4   0x0C
#define T_VT   0x11
#define T_CLS  0x12
#define FLAG_STATIC 0x0010

typedef void *BNGDomain, *BNGAssembly, *BNGImage, *BNGClass, *BNGMethod, *BNGType;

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
    fn_class_type class_type;
    fn_type_object type_object;
} BNGIL;

static BNGIL gIL;
void *gUnity;
static BOOL gAttached;
static BOOL gHooksReady;

BOOL gGod, gInfAmmo, gNoRecoil, gNoSpread, gInfBuild;
BOOL gSpeedOn, gFovOn, gEspOn;
float gSpeed = 2.0f, gFov = 100.0f;

static NSMutableArray<NSString *> *gDiag;
static NSString *gLogPath;

static void *gCamMain, *gCamSetFov, *gCamGetFov, *gSetTimeScale;
static float gFovBase = 60.0f;
static BOOL  gFovCaptured;

static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;

/* ---------------- log ---------------- */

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
    if (!h) {
        [s writeToFile:gLogPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        return;
    }
    [h seekToEndOfFile];
    [h writeData:[[s stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
    [h closeFile];
}

static void bng_diag(NSString *label, BOOL ok) {
    pthread_mutex_lock(&gLock);
    if (!gDiag) gDiag = [NSMutableArray array];
    [gDiag addObject:[NSString stringWithFormat:@"%@ %@", ok ? @"OK  " : @"MISS", label]];
    pthread_mutex_unlock(&gLock);
    bng_log(@"%@ %@", ok ? @"OK  " : @"MISS", label);
}

NSString *BNGDiagReport(void) {
    pthread_mutex_lock(&gLock);
    NSString *r = gDiag ? [gDiag componentsJoinedByString:@"\n"] : @"(none)";
    pthread_mutex_unlock(&gLock);
    return r;
}

int BNGDiagTotal(void) {
    pthread_mutex_lock(&gLock);
    int n = (int)gDiag.count;
    pthread_mutex_unlock(&gLock);
    return n;
}

int BNGDiagOK(void) {
    pthread_mutex_lock(&gLock);
    int n = 0;
    for (NSString *s in gDiag) if ([s hasPrefix:@"OK"]) n++;
    pthread_mutex_unlock(&gLock);
    return n;
}

/* ---------------- memory ---------------- */

static BOOL bng_writable(void *addr, size_t len) {
    if (!addr) return NO;
    uintptr_t page = (uintptr_t)addr & ~(uintptr_t)(getpagesize() - 1);
    size_t span = ((uintptr_t)addr + len) - page;
    if (vm_protect(mach_task_self(), page, span, false,
                   VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) == KERN_SUCCESS)
        return YES;
    return mprotect((void *)page, span, PROT_READ | PROT_WRITE) == 0;
}

/* ---------------- symbols ---------------- */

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

#define SYM(f, n) gIL.f = (void *)dlsym(gUnity, n)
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
    SYM(class_type, "il2cpp_class_get_type");
    SYM(type_object, "il2cpp_type_get_object");
#undef SYM
}

/* كل شرط لازم للهوك */
static BOOL bng_can_hook(void) {
    return gIL.domain_get && gIL.domain_assemblies && gIL.assembly_image &&
           gIL.image_name && gIL.image_class_count && gIL.image_class &&
           gIL.class_name && gIL.class_methods && gIL.method_name &&
           gIL.method_param_count && gIL.method_param && gIL.method_return &&
           gIL.method_flags && gIL.type_type;
}

static BNGDomain bng_domain(void) {
    if (!gIL.domain_get) return NULL;
    BNGDomain d = gIL.domain_get();
    if (!d) return NULL;
    if (gIL.thread_attach && !gAttached) { gIL.thread_attach(d); gAttached = YES; }
    return d;
}

static BOOL bng_image_loaded(const char *want) {
    BNGDomain d = bng_domain();
    if (!d || !gIL.domain_assemblies) return NO;
    size_t n = 0;
    const BNGAssembly *a = gIL.domain_assemblies(d, &n);
    if (!a) return NO;
    if (n > 8192) n = 8192;
    for (size_t i = 0; i < n; i++) {
        BNGImage img = gIL.assembly_image(a[i]);
        if (!img) continue;
        const char *in = gIL.image_name ? gIL.image_name(img) : NULL;
        if (in && strcmp(in, want) == 0) return YES;
    }
    return NO;
}

/* ---------------- search ---------------- */

static BNGClass bng_find_class(const char *image, const char *cls) {
    BNGDomain d = bng_domain();
    if (!d || !gIL.class_name) return NULL;

    size_t n = 0;
    const BNGAssembly *a = gIL.domain_assemblies(d, &n);
    if (!a) return NULL;
    if (n > 8192) n = 8192;

    for (size_t i = 0; i < n; i++) {
        BNGImage img = gIL.assembly_image(a[i]);
        if (!img) continue;
        const char *in = gIL.image_name ? gIL.image_name(img) : NULL;
        if (image && in && strcmp(in, image) != 0) continue;

        size_t cc = gIL.image_class_count(img);
        if (cc > 400000) cc = 400000;
        for (size_t c = 0; c < cc; c++) {
            BNGClass k = gIL.image_class(img, c);
            if (!k) continue;
            const char *kn = gIL.class_name(k);
            if (kn && strcmp(kn, cls) == 0) return k;
        }
    }
    return NULL;
}

static BNGMethod bng_find_method(const char *image, const char *cls, const char *mth,
                                 int argc, int t0, BOOL needVoid, BOOL needInstance) {
    BNGClass root = bng_find_class(image, cls);
    if (!root) return NULL;

    int depth = 0;
    for (BNGClass k = root; k && depth < 24; k = gIL.class_parent ? gIL.class_parent(k) : NULL, depth++) {
        void *it = NULL;
        BNGMethod m;
        int guard = 0;
        while ((m = gIL.class_methods(k, &it)) && guard++ < 20000) {
            const char *mn = gIL.method_name ? gIL.method_name(m) : NULL;
            if (!mn || strcmp(mn, mth) != 0) continue;
            if ((int)gIL.method_param_count(m) != argc) continue;

            if (needInstance && gIL.method_flags) {
                uint32_t f = 0;
                gIL.method_flags(m, &f);
                if (f & FLAG_STATIC) continue;
            }
            if (needVoid) {
                const void *rt = gIL.method_return(m);
                if (!rt || gIL.type_type(rt) != T_VOID) continue;
            }
            if (t0 > 0) {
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
        if (orig && *orig) return YES;
        BNGMethod m = bng_find_method(IMG_GAME, cls, mth, argc, t0, YES, YES);
        if (!m) { bng_diag(label, NO); return NO; }
        void **slot = (void **)m;
        if (!bng_writable(slot, sizeof(void *))) { bng_diag(label, NO); return NO; }
        void *old = *slot;
        if (!old) { bng_diag(label, NO); return NO; }
        *slot = repl;
        if (orig) *orig = old;
        bng_diag(label, YES);
        usleep(80000);
        return YES;
    } @catch (NSException *e) {
        bng_diag(label, NO);
        return NO;
    }
}

/* ---------------- hooks ---------------- */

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

/* ---------------- install ---------------- */

static void bng_install_hooks(void) {
    bng_install(@"God (Player.TakeDamage)",       "Player",           "TakeDamage",      1, T_R4, (void *)h_dmg,  (void **)&o_dmg);
    bng_install(@"God (PlayerHealth.TakeDamage)", "PlayerHealth",     "TakeDamage",      1, T_R4, (void *)h_dmg,  (void **)&o_dmg);
    bng_install(@"God (Health.TakeDamage)",       "Health",           "TakeDamage",      1, T_R4, (void *)h_dmg,  (void **)&o_dmg);
    bng_install(@"Ammo (Weapon.ConsumeAmmo)",     "Weapon",           "ConsumeAmmo",     1, T_I4, (void *)h_ammo, (void **)&o_ammo);
    bng_install(@"Ammo (WeaponController)",       "WeaponController", "ConsumeAmmo",     1, T_I4, (void *)h_ammo, (void **)&o_ammo);
    bng_install(@"Recoil (Weapon.AddRecoil)",     "Weapon",           "AddRecoil",       1, T_R4, (void *)h_rec,  (void **)&o_rec);
    bng_install(@"Spread (Weapon.AddSpread)",     "Weapon",           "AddSpread",       1, T_R4, (void *)h_spr,  (void **)&o_spr);
    bng_install(@"Build (BuildSystem)",           "BuildSystem",      "ConsumeResource", 1, T_I4, (void *)h_res,  (void **)&o_res);
    bng_install(@"Build (Builder)",               "Builder",          "ConsumeResource", 1, T_I4, (void *)h_res,  (void **)&o_res);
}

static void bng_install_misc(void) {
    gSetTimeScale = (void *)bng_find_method(IMG_UNITY, "Time", "set_timeScale",
                                            1, T_R4, NO, NO);
    bng_diag(@"Speed (Time.set_timeScale)", gSetTimeScale != NULL);

    BNGClass ck = bng_find_class(IMG_UNITY, "Camera");
    if (ck && gIL.class_methods) {
        void *it = NULL;
        BNGMethod m;
        int guard = 0;
        while ((m = gIL.class_methods(ck, &it)) && guard++ < 4000) {
            const char *mn = gIL.method_name ? gIL.method_name(m) : NULL;
            if (!mn) continue;
            if (!gCamMain   && strcmp(mn, "get_main") == 0)        { gCamMain = m;   continue; }
            if (!gCamSetFov && strcmp(mn, "set_fieldOfView") == 0) { gCamSetFov = m; continue; }
            if (!gCamGetFov && strcmp(mn, "get_fieldOfView") == 0) { gCamGetFov = m; continue; }
        }
    }
    bng_diag(@"FOV (Camera)", gCamMain && gCamSetFov);

    BNGClass pcls = bng_find_class(IMG_GAME, "Player");
    if (pcls && gIL.class_type && gIL.type_object) {
        BNGType ty = gIL.class_type(pcls);
        void *tobj = ty ? gIL.type_object(ty) : NULL;
        void *fnd = (void *)bng_find_method(IMG_UNITY, "Object", "FindObjectsOfType", 1, T_CLS, NO, NO);
        void *gtr = (void *)bng_find_method(IMG_UNITY, "Component", "get_transform", 0, 0, NO, YES);
        void *gpo = (void *)bng_find_method(IMG_UNITY, "Transform", "get_position", 0, 0, NO, YES);
        void *w2s = (void *)bng_find_method(IMG_UNITY, "Camera", "WorldToScreenPoint", 1, T_VT, NO, YES);
        if (tobj && fnd && gtr && gpo && w2s) {
            BNGEspConfigure(fnd, gtr, gpo, w2s, tobj);
            bng_diag(@"ESP", YES);
        } else {
            bng_diag(@"ESP", NO);
        }
    } else {
        bng_diag(@"ESP", NO);
    }
}

static void bng_install_all(void) {
    @try { bng_install_hooks(); } @catch (NSException *e) { }
    @try { bng_install_misc();  } @catch (NSException *e) { }
    gHooksReady = YES;
    bng_log(@"pass: %d/%d", BNGDiagOK(), BNGDiagTotal());
}

/* ---------------- features ---------------- */

void *BNGCam(void) {
    if (!gHooksReady || !gCamMain) return NULL;
    void *c = ((void *(*)(void))gCamMain)();
    if (c && !gFovCaptured && gCamGetFov) {
        gFovBase = ((float (*)(void *))gCamGetFov)(c);
        gFovCaptured = YES;
    }
    return c;
}

void BNGApplySpeed(void) {
    if (!gHooksReady || !gSetTimeScale) return;
    float v = gSpeedOn ? gSpeed : 1.0f;
    ((void (*)(float))gSetTimeScale)(v);
}

void BNGApplyFov(void) {
    if (!gHooksReady || !gCamSetFov) return;
    void *c = BNGCam();
    if (!c) return;
    float v = gFovOn ? gFov : gFovBase;
    ((void (*)(void *, float))gCamSetFov)(c, v);
}

/* ---------------- start ---------------- */

static void bng_timers(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
            @try { BNGApplySpeed(); BNGApplyFov(); } @catch (NSException *e) { }
        }];
        [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) {
            if (gEspOn) @try { BNGEspTick(); } @catch (NSException *e) { }
        }];
    });
}

void BNGCoreStart(void) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        bng_resolve_symbols();

        if (!bng_can_hook()) {
            bng_diag(@"il2cpp symbols", NO);
            bng_log(@"missing il2cpp exports - UI only");
            return;
        }
        bng_diag(@"il2cpp symbols", YES);

        for (int i = 0; i < 40; i++) {
            @autoreleasepool {
                @try {
                    if (bng_domain() && bng_image_loaded(IMG_GAME)) break;
                } @catch (NSException *e) { }
            }
            usleep(1000000);
        }

        if (!bng_image_loaded(IMG_GAME)) {
            bng_diag(@"Assembly-CSharp loaded", NO);
            return;
        }
        bng_diag(@"Assembly-CSharp loaded", YES);

        sleep(2);
        @autoreleasepool {
            @try { bng_install_all(); } @catch (NSException *e) { bng_log(@"install: %@", e.reason); }
        }
        bng_timers();
    });
}
