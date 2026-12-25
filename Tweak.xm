#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <dlfcn.h>
#include <atomic>
#include <stdint.h>
#include <string.h>
#include <math.h>

// Verified RVAs in UnityFramework (__TEXT vmaddr = 0)
static constexpr uintptr_t kSetAzimuthRadRVA               = 0x1F850B8;
static constexpr uintptr_t kSetTipOffsetRVA                = 0x1F85718;
static constexpr uintptr_t kSetElevationDegRVA             = 0x1F855A8;
static constexpr uintptr_t kExecuteShotProgrammaticallyRVA = 0x1FF9784;
static constexpr uintptr_t kGetCanSubmitShotNowRVA         = 0x1F66198;
static constexpr uintptr_t kFindObjectsByTypeRVA           = 0x4BC7534;
static constexpr uintptr_t kCanSkipPlaybackRVA             = 0x1FD45F0;
static constexpr uintptr_t kBackgroundShotActiveRVA        = 0x1FBBB90;

// IL2CPP C API types resolved via dlsym
typedef void *(*il2cpp_domain_get_t)(void);
typedef void *(*il2cpp_thread_attach_t)(void *domain);
typedef void **(*il2cpp_domain_get_assemblies_t)(void *domain, size_t *size);
typedef void *(*il2cpp_assembly_get_image_t)(void *assembly);
typedef const char *(*il2cpp_image_get_name_t)(void *image);
typedef void *(*il2cpp_class_from_name_t)(void *image, const char *namespaze, const char *name);
typedef void *(*il2cpp_class_get_type_t)(void *klass);
typedef void *(*il2cpp_type_get_object_t)(void *type);
typedef void *(*il2cpp_class_get_field_from_name_t)(void *klass, const char *name);
typedef void (*il2cpp_field_get_value_t)(void *obj, void *field, void *value);
typedef void (*il2cpp_field_set_value_t)(void *obj, void *field, void *value);
typedef void *(*il2cpp_class_get_method_from_name_t)(void *klass, const char *name, int argsCount);
typedef void *(*il2cpp_runtime_invoke_t)(void *method, void *obj, void **params, void **exc);
typedef void *(*il2cpp_object_unbox_t)(void *obj);

struct Il2CppArrayHeader {
    void *klass;
    void *monitor;
    void *bounds;
    uintptr_t max_length;
    void *vector[1];
};

// MatchAiDecision layout (unboxed)
struct MatchAiDecisionBuf {
    uint8_t pad0[8];
    double speedMps;      // +0x08
    double azimuthRad;    // +0x10
    double elevationDeg;  // +0x18
    double tipOffsetA;    // +0x20
    double tipOffsetB;    // +0x28
};

static std::atomic_bool gAutoPlay(false);
static uintptr_t gUnitySlide = 0;
static bool gSlideFound = false;
static double gLastShotTime = 0;
static double gHoldStatusUntil = 0;

static il2cpp_domain_get_t fn_domain_get = nullptr;
static il2cpp_thread_attach_t fn_thread_attach = nullptr;
static il2cpp_domain_get_assemblies_t fn_get_assemblies = nullptr;
static il2cpp_assembly_get_image_t fn_get_image = nullptr;
static il2cpp_image_get_name_t fn_image_get_name = nullptr;
static il2cpp_class_from_name_t fn_class_from_name = nullptr;
static il2cpp_class_get_type_t fn_class_get_type = nullptr;
static il2cpp_type_get_object_t fn_type_get_object = nullptr;
static il2cpp_class_get_field_from_name_t fn_get_field = nullptr;
static il2cpp_field_get_value_t fn_field_get = nullptr;
static il2cpp_field_set_value_t fn_field_set = nullptr;
static il2cpp_class_get_method_from_name_t fn_get_method = nullptr;
static il2cpp_runtime_invoke_t fn_runtime_invoke = nullptr;
static il2cpp_object_unbox_t fn_unbox = nullptr;

static void *gRunnerClass = nullptr;
static void *gRunnerTypeObj = nullptr;
static void *gFldBackend = nullptr;
static void *gFldBridge = nullptr;
static void *gFldShotConfig = nullptr;
static void *gFldStateMachine = nullptr;
static void *gFldExternalSnapshot = nullptr;
static void *gFldExternalBalls = nullptr;
static void *gFldCurrentBalls = nullptr;

static bool InitIl2CppApi(void) {
    if (!gSlideFound) {
        for (uint32_t i = 0; i < _dyld_image_count(); ++i) {
            const char *name = _dyld_get_image_name(i);
            if (name && strstr(name, "UnityFramework.framework/UnityFramework")) {
                gUnitySlide = (uintptr_t)_dyld_get_image_vmaddr_slide(i);
                gSlideFound = true;
                break;
            }
        }
    }
    if (!gSlideFound) return false;
    if (!fn_domain_get) {
        fn_domain_get      = (il2cpp_domain_get_t)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
        fn_thread_attach   = (il2cpp_thread_attach_t)dlsym(RTLD_DEFAULT, "il2cpp_thread_attach");
        fn_get_assemblies  = (il2cpp_domain_get_assemblies_t)dlsym(RTLD_DEFAULT, "il2cpp_domain_get_assemblies");
        fn_get_image       = (il2cpp_assembly_get_image_t)dlsym(RTLD_DEFAULT, "il2cpp_assembly_get_image");
        fn_image_get_name  = (il2cpp_image_get_name_t)dlsym(RTLD_DEFAULT, "il2cpp_image_get_name");
        fn_class_from_name = (il2cpp_class_from_name_t)dlsym(RTLD_DEFAULT, "il2cpp_class_from_name");
        fn_class_get_type  = (il2cpp_class_get_type_t)dlsym(RTLD_DEFAULT, "il2cpp_class_get_type");
        fn_type_get_object = (il2cpp_type_get_object_t)dlsym(RTLD_DEFAULT, "il2cpp_type_get_object");
        fn_get_field       = (il2cpp_class_get_field_from_name_t)dlsym(RTLD_DEFAULT, "il2cpp_class_get_field_from_name");
        fn_field_get       = (il2cpp_field_get_value_t)dlsym(RTLD_DEFAULT, "il2cpp_field_get_value");
        fn_field_set       = (il2cpp_field_set_value_t)dlsym(RTLD_DEFAULT, "il2cpp_field_set_value");
        fn_get_method      = (il2cpp_class_get_method_from_name_t)dlsym(RTLD_DEFAULT, "il2cpp_class_get_method_from_name");
        fn_runtime_invoke  = (il2cpp_runtime_invoke_t)dlsym(RTLD_DEFAULT, "il2cpp_runtime_invoke");
        fn_unbox           = (il2cpp_object_unbox_t)dlsym(RTLD_DEFAULT, "il2cpp_object_unbox");
    }
    return fn_domain_get && fn_thread_attach && fn_get_assemblies && fn_get_image &&
           fn_image_get_name && fn_class_from_name && fn_class_get_type && fn_type_get_object &&
           fn_get_field && fn_field_get && fn_field_set && fn_get_method && fn_runtime_invoke && fn_unbox;
}

static void *FindImageByName(const char *targetName) {
    void *domain = fn_domain_get();
    if (!domain) return nullptr;
    fn_thread_attach(domain);
    size_t count = 0;
    void **assemblies = fn_get_assemblies(domain, &count);
    if (!assemblies) return nullptr;
    for (size_t i = 0; i < count; ++i) {
        void *img = fn_get_image(assemblies[i]);
        if (!img) continue;
        const char *name = fn_image_get_name(img);
        if (name && strstr(name, targetName)) return img;
    }
    return nullptr;
}

static bool EnsureRunnerMetadata(void) {
    if (!InitIl2CppApi()) return false;
    void *domain = fn_domain_get();
    if (domain) fn_thread_attach(domain);
    if (!gRunnerTypeObj) {
        void *img = FindImageByName("Billiards.Match.Runtime");
        if (!img) return false;
        gRunnerClass = fn_class_from_name(img, "Billiards.Match.Runtime", "MatchSessionRunner");
        if (!gRunnerClass) return false;
        void *type = fn_class_get_type(gRunnerClass);
        if (!type) return false;
        gRunnerTypeObj       = fn_type_get_object(type);
        gFldBackend          = fn_get_field(gRunnerClass, "_backend");
        gFldBridge           = fn_get_field(gRunnerClass, "_rulesBridge");
        gFldShotConfig       = fn_get_field(gRunnerClass, "_shotConfig");
        gFldStateMachine     = fn_get_field(gRunnerClass, "_stateMachine");
        gFldExternalSnapshot = fn_get_field(gRunnerClass, "_externalAuthoritativeSnapshot");
        gFldExternalBalls    = fn_get_field(gRunnerClass, "_externalAuthoritativeBalls");
        gFldCurrentBalls     = fn_get_field(gRunnerClass, "_currentBallsBuffer");
    }
    return gRunnerTypeObj != nullptr;
}

static void *GetFieldPtr(void *obj, void *field) {
    if (!obj || !field) return nullptr;
    void *val = nullptr;
    fn_field_get(obj, field, &val);
    return val;
}

static void *GetActiveMatchRunner(size_t *outCount) {
    if (outCount) *outCount = 0;
    if (!EnsureRunnerMetadata()) return nullptr;
    using FindObjectsByTypeFn = Il2CppArrayHeader *(*)(void *typeObj, int32_t findInactive, int32_t sortMode, void *method);
    auto findFn = (FindObjectsByTypeFn)(gUnitySlide + kFindObjectsByTypeRVA);
    Il2CppArrayHeader *arr = findFn(gRunnerTypeObj, 0, 0, nullptr);
    if (!arr || arr->max_length == 0) return nullptr;
    if (outCount) *outCount = (size_t)arr->max_length;
    for (uintptr_t i = 0; i < arr->max_length; ++i) {
        void *r = arr->vector[i];
        if (!r) continue;
        if (GetFieldPtr(r, gFldBackend) && GetFieldPtr(r, gFldStateMachine)) return r;
    }
    return arr->vector[0];
}

static bool CanRunnerSubmitShot(void *runner) {
    if (!runner || !gSlideFound) return false;
    void *stateMachine = GetFieldPtr(runner, gFldStateMachine);
    if (!stateMachine) return false;
    using GetCanSubmitFn = uint8_t (*)(void *sm, void *method);
    auto fn = (GetCanSubmitFn)(gUnitySlide + kGetCanSubmitShotNowRVA);
    return (fn(stateMachine, nullptr) & 1) != 0;
}

static bool IsShotPlaybackActive(void *runner) {
    if (!runner || !gSlideFound) return true;
    using RunnerBoolFn = uint8_t (*)(void *, void *);
    auto canSkip = (RunnerBoolFn)(gUnitySlide + kCanSkipPlaybackRVA);
    auto backgroundActive = (RunnerBoolFn)(gUnitySlide + kBackgroundShotActiveRVA);
    return (canSkip(runner, nullptr) & 1) || (backgroundActive(runner, nullptr) & 1);
}

static NSString *ExecuteAiShotOnRunner(void *runner, size_t count) {
    if (!runner || !gSlideFound) return @"Chưa vào trận";
    if (IsShotPlaybackActive(runner)) return @"Chờ cú trước kết thúc";
    if (!CanRunnerSubmitShot(runner)) return @"Chưa thể bắn";
    void *backend      = GetFieldPtr(runner, gFldBackend);
    void *bridge       = GetFieldPtr(runner, gFldBridge);
    void *shotConfig   = GetFieldPtr(runner, gFldShotConfig);
    void *stateMachine = GetFieldPtr(runner, gFldStateMachine);

    if (!backend || !shotConfig) {
        return [NSString stringWithFormat:@"Thiếu ptr B=%d R=%d SC=%d S=%d N=%zu",
                backend != nullptr, bridge != nullptr, shotConfig != nullptr, stateMachine != nullptr, count];
    }

    static void *plannerKlass = nullptr;
    static void *chooseAuthMethod = nullptr;
    static void *chooseSnapMethod = nullptr;
    if (!plannerKlass) {
        void *domImg = FindImageByName("Billiards.Match.Domain");
        if (domImg) {
            plannerKlass = fn_class_from_name(domImg, "Billiards.Match.Domain", "MatchAiPlanner");
            if (plannerKlass) {
                chooseAuthMethod = fn_get_method(plannerKlass, "ChooseAuthoritativeShot", 4);
                chooseSnapMethod = fn_get_method(plannerKlass, "ChooseShotFromSnapshot", 7);
            }
        }
    }

    int32_t tier = 7; // WorldClass
    int32_t seed = (int32_t)(CFAbsoluteTimeGetCurrent() * 1000.0);
    void *exc = nullptr;
    void *boxedDec = nullptr;

    if (bridge && chooseAuthMethod) {
        void *params[4] = { backend, bridge, &tier, &seed };
        boxedDec = fn_runtime_invoke(chooseAuthMethod, nullptr, params, &exc);
    } else if (chooseSnapMethod) {
        // AuthoritativeGameplayStateSnapshot is a reference type, not a value type.
        void *snapshot = GetFieldPtr(runner, gFldExternalSnapshot);
        void *balls = GetFieldPtr(runner, gFldExternalBalls);
        if (!balls) balls = GetFieldPtr(runner, gFldCurrentBalls);
        if (!snapshot || !balls) {
            return [NSString stringWithFormat:@"Online thiếu Snp=%d Bls=%d",
                    snapshot != nullptr, balls != nullptr];
        }
        uintptr_t cancelTokenZero = 0;
        double maxThinkSec = 0.5;
        void *params[7] = { backend, snapshot, balls, &tier, &seed, &cancelTokenZero, &maxThinkSec };
        boxedDec = fn_runtime_invoke(chooseSnapMethod, nullptr, params, &exc);
    } else {
        return @"Không tìm thấy Planner";
    }

    if (exc || !boxedDec) {
        return exc ? @"AI exception (đã chặn văng)" : @"AI trả về null";
    }

    void *unboxed = fn_unbox(boxedDec);
    if (!unboxed) return @"AI không có dữ liệu cú đánh";
    MatchAiDecisionBuf dec;
    memcpy(&dec, unboxed, sizeof(dec));
    if (!isfinite(dec.speedMps) || !isfinite(dec.azimuthRad) ||
        !isfinite(dec.elevationDeg) || !isfinite(dec.tipOffsetA) ||
        !isfinite(dec.tipOffsetB) || dec.speedMps <= 0.05 || dec.speedMps > 50.0) {
        return [NSString stringWithFormat:@"AI kẹt speed=%.2f", dec.speedMps];
    }

    using SetAzimuthFn   = void (*)(void *ctrl, double rad, void *method);
    using SetTipFn       = void (*)(void *ctrl, double a, double b, int32_t flag, void *method);
    using SetElevationFn = void (*)(void *ctrl, double deg, int32_t flag, void *method);
    using ExecShotFn     = void (*)(void *runner, double speed, int32_t instant, uintptr_t nullableZero, void *method);

    ((SetAzimuthFn)(gUnitySlide + kSetAzimuthRadRVA))(shotConfig, dec.azimuthRad, nullptr);
    ((SetTipFn)(gUnitySlide + kSetTipOffsetRVA))(shotConfig, dec.tipOffsetA, dec.tipOffsetB, 1, nullptr);
    ((SetElevationFn)(gUnitySlide + kSetElevationDegRVA))(shotConfig, dec.elevationDeg * (180.0 / 3.14159265358979323846), 1, nullptr);
    ((ExecShotFn)(gUnitySlide + kExecuteShotProgrammaticallyRVA))(runner, dec.speedMps, 0, 0, nullptr);
    return [NSString stringWithFormat:@"Đã bắn! v=%.1f", dec.speedMps];
}

@interface BilliardMenu : NSObject
@property(nonatomic,strong) UIButton *button;
@property(nonatomic,strong) UIView *panel;
@property(nonatomic,strong) UILabel *statusLabel;
+ (instancetype)shared;
- (void)attach;
- (void)tick;
@end

@implementation BilliardMenu
+ (instancetype)shared { static BilliardMenu *m; static dispatch_once_t once; dispatch_once(&once, ^{ m=[BilliardMenu new]; }); return m; }
- (void)autoPlayChanged:(UISwitch *)sender { gAutoPlay.store(sender.on, std::memory_order_relaxed); }
- (void)shootNowTapped {
    size_t count = 0;
    void *runner = GetActiveMatchRunner(&count);
    self.statusLabel.text = ExecuteAiShotOnRunner(runner, count);
    gHoldStatusUntil = CFAbsoluteTimeGetCurrent() + 2.5;
}
- (void)toggle { self.panel.hidden = !self.panel.hidden; }
- (void)drag:(UIPanGestureRecognizer *)g {
    UIView *v=g.view, *parent=v.superview; CGPoint delta=[g translationInView:parent];
    CGPoint c=v.center; c.x=MAX(24,MIN(parent.bounds.size.width-24,c.x+delta.x)); c.y=MAX(24,MIN(parent.bounds.size.height-24,c.y+delta.y)); v.center=c; [g setTranslation:CGPointZero inView:parent];
}
- (void)tick {
    [self attach];
    if (!gAutoPlay.load(std::memory_order_relaxed)) return;

    double now = CFAbsoluteTimeGetCurrent();
    size_t count = 0;
    void *runner = GetActiveMatchRunner(&count);
    if (!runner) {
        if (now > gHoldStatusUntil) self.statusLabel.text = @"Chưa vào trận";
        return;
    }
    if (IsShotPlaybackActive(runner)) {
        self.statusLabel.text = @"Chờ cú trước kết thúc";
        return;
    }
    if (now - gLastShotTime >= 2.5 && CanRunnerSubmitShot(runner)) {
        gLastShotTime = now;
        self.statusLabel.text = ExecuteAiShotOnRunner(runner, count);
        gHoldStatusUntil = now + 2.5;
    } else if (now > gHoldStatusUntil) {
        self.statusLabel.text = @"Đã kết nối trận (chờ lượt)";
    }
}
- (void)attach {
    UIWindow *window = UIApplication.sharedApplication.keyWindow;
    if (!window) {
        if (@available(iOS 13.0, *)) {
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if ([scene isKindOfClass:[UIWindowScene class]]) {
                    UIWindowScene *ws = (UIWindowScene *)scene;
                    for (UIWindow *w in ws.windows) {
                        if (w.isKeyWindow) { window = w; break; }
                    }
                    if (!window) window = ws.windows.firstObject;
                    if (window) break;
                }
            }
        }
    }
    if (!window) window = UIApplication.sharedApplication.windows.firstObject;
    if (!window) return;
    if (self.button.superview == window) return;
    [self.button removeFromSuperview]; [self.panel removeFromSuperview];

    self.button=[UIButton buttonWithType:UIButtonTypeSystem]; self.button.frame=CGRectMake(20,100,48,48);
    self.button.backgroundColor=[UIColor colorWithWhite:0.13 alpha:0.9]; self.button.layer.cornerRadius=24;
    [self.button setTitle:@"●" forState:UIControlStateNormal]; [self.button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [self.button addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    [self.button addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];

    self.panel=[[UIView alloc] initWithFrame:CGRectMake(76,100,250,150)];
    self.panel.backgroundColor=[UIColor colorWithWhite:0.12 alpha:0.95];
    self.panel.layer.cornerRadius=12;
    self.panel.hidden=YES;

    UILabel *l=[[UILabel alloc] initWithFrame:CGRectMake(12,14,170,36)];
    l.text=@"Tự động chơi (Auto)"; l.textColor=UIColor.whiteColor; l.font=[UIFont systemFontOfSize:14];
    [self.panel addSubview:l];
    UISwitch *s=[[UISwitch alloc] initWithFrame:CGRectMake(188,16,0,0)];
    s.on=gAutoPlay.load(std::memory_order_relaxed);
    [s addTarget:self action:@selector(autoPlayChanged:) forControlEvents:UIControlEventValueChanged];
    [self.panel addSubview:s];

    UIButton *shootBtn=[UIButton buttonWithType:UIButtonTypeSystem];
    shootBtn.frame=CGRectMake(12,64,226,36);
    shootBtn.backgroundColor=[UIColor colorWithRed:0.15 green:0.55 blue:0.95 alpha:1.0];
    shootBtn.layer.cornerRadius=8;
    [shootBtn setTitle:@"Bắn Auto 1 phát (Test)" forState:UIControlStateNormal];
    [shootBtn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [shootBtn addTarget:self action:@selector(shootNowTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:shootBtn];

    self.statusLabel=[[UILabel alloc] initWithFrame:CGRectMake(12,110,226,26)];
    self.statusLabel.text=@"Sẵn sàng (Online+Offline)";
    self.statusLabel.textColor=UIColor.lightGrayColor;
    self.statusLabel.font=[UIFont systemFontOfSize:12];
    [self.panel addSubview:self.statusLabel];

    [window addSubview:self.panel];
    [window addSubview:self.button];
}
@end

__attribute__((constructor))
static void BilliardModInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[BilliardMenu shared] attach];
        [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
            [[BilliardMenu shared] tick];
        }];
    });
}
