#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <dlfcn.h>
#include <atomic>
#include <stdint.h>
#include <string.h>

// Verified RVAs in UnityFramework (__TEXT vmaddr = 0)
static constexpr uintptr_t kChooseAuthoritativeShotRVA    = 0x1F4E034;
static constexpr uintptr_t kSetAzimuthRadRVA              = 0x1F850B8;
static constexpr uintptr_t kSetTipOffsetRVA               = 0x1F85718;
static constexpr uintptr_t kSetElevationDegRVA            = 0x1F855A8;
static constexpr uintptr_t kExecuteShotProgrammaticallyRVA= 0x1FF9784;
static constexpr uintptr_t kFindObjectsByTypeRVA          = 0x4BC7534;

// Minimal IL2CPP C API types resolved via dlsym
typedef void *(*il2cpp_domain_get_t)(void);
typedef void *(*il2cpp_thread_attach_t)(void *domain);
typedef void **(*il2cpp_domain_get_assemblies_t)(void *domain, size_t *size);
typedef void *(*il2cpp_assembly_get_image_t)(void *assembly);
typedef const char *(*il2cpp_image_get_name_t)(void *image);
typedef void *(*il2cpp_class_from_name_t)(void *image, const char *namespaze, const char *name);
typedef void *(*il2cpp_class_get_type_t)(void *klass);
typedef void *(*il2cpp_type_get_object_t)(void *type);
typedef void *(*il2cpp_class_get_method_from_name_t)(void *klass, const char *name, int argsCount);
typedef void *(*il2cpp_runtime_invoke_t)(void *method, void *obj, void **params, void **exc);

struct Il2CppArrayHeader {
    void *klass;
    void *monitor;
    void *bounds;
    uintptr_t max_length;
    void *vector[1];
};

// MatchAiDecision returned via sret (x8)
struct MatchAiDecisionBuf {
    uint8_t pad0[8];
    double speedMps;      // +0x08
    double azimuthRad;    // +0x10
    double elevationDeg;  // +0x18
    double tipOffsetA;    // +0x20
    double tipOffsetB;    // +0x28
    uint8_t rest[208];    // +0x30..+0xFF safety padding
};

static std::atomic_bool gLongAim(false);
static std::atomic_bool gAutoPlay(false);
static uintptr_t gUnitySlide = 0;
static bool gSlideFound = false;
static double gLastShotTime = 0;

static il2cpp_domain_get_t fn_domain_get = nullptr;
static il2cpp_thread_attach_t fn_thread_attach = nullptr;
static il2cpp_domain_get_assemblies_t fn_get_assemblies = nullptr;
static il2cpp_assembly_get_image_t fn_get_image = nullptr;
static il2cpp_image_get_name_t fn_image_get_name = nullptr;
static il2cpp_class_from_name_t fn_class_from_name = nullptr;
static il2cpp_class_get_type_t fn_class_get_type = nullptr;
static il2cpp_type_get_object_t fn_type_get_object = nullptr;
static il2cpp_class_get_method_from_name_t fn_get_method = nullptr;
static il2cpp_runtime_invoke_t fn_runtime_invoke = nullptr;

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
        fn_get_method      = (il2cpp_class_get_method_from_name_t)dlsym(RTLD_DEFAULT, "il2cpp_class_get_method_from_name");
        fn_runtime_invoke  = (il2cpp_runtime_invoke_t)dlsym(RTLD_DEFAULT, "il2cpp_runtime_invoke");
    }
    return fn_domain_get && fn_thread_attach && fn_get_assemblies && fn_get_image &&
           fn_image_get_name && fn_class_from_name && fn_class_get_type && fn_type_get_object;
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

static void *GetActiveMatchRunner(void) {
    if (!InitIl2CppApi()) return nullptr;
    static void *runnerTypeObj = nullptr;
    if (!runnerTypeObj) {
        void *img = FindImageByName("Billiards.Match.Runtime");
        if (!img) return nullptr;
        void *klass = fn_class_from_name(img, "Billiards.Match.Runtime", "MatchSessionRunner");
        if (!klass) return nullptr;
        void *type = fn_class_get_type(klass);
        if (!type) return nullptr;
        runnerTypeObj = fn_type_get_object(type);
    } else {
        void *domain = fn_domain_get();
        if (domain) fn_thread_attach(domain);
    }
    if (!runnerTypeObj) return nullptr;

    using FindObjectsByTypeFn = Il2CppArrayHeader *(*)(void *typeObj, int32_t findInactive, int32_t sortMode, void *method);
    auto findFn = (FindObjectsByTypeFn)(gUnitySlide + kFindObjectsByTypeRVA);
    Il2CppArrayHeader *arr = findFn(runnerTypeObj, 0, 0, nullptr);
    if (!arr || arr->max_length == 0) return nullptr;
    return arr->vector[0];
}

static bool CanRunnerSubmitShot(void *runner) {
    if (!runner || !fn_get_method || !fn_runtime_invoke) return true;
    void *stateMachine = *(void **)((uintptr_t)runner + 0x90);
    if (!stateMachine) return false;
    static void *canSubmitMethod = nullptr;
    if (!canSubmitMethod) {
        void *img = FindImageByName("Billiards.Match.Domain");
        if (img) {
            void *smKlass = fn_class_from_name(img, "Billiards.Match.Domain", "MatchStateMachine");
            if (smKlass) canSubmitMethod = fn_get_method(smKlass, "CanSubmitShotNow", 0);
        }
    }
    if (!canSubmitMethod) return true;
    void *exc = nullptr;
    void *res = fn_runtime_invoke(canSubmitMethod, stateMachine, nullptr, &exc);
    if (exc || !res) return false;
    uint8_t val = *(uint8_t *)((uintptr_t)res + 0x10);
    return val != 0;
}

static const char *ExecuteAiShotOnRunner(void *runner) {
    if (!runner || !gSlideFound) return "Chưa vào trận";
    void *backend = *(void **)((uintptr_t)runner + 0x540);
    void *bridge  = *(void **)((uintptr_t)runner + 0x310);
    void *aimCtrl = *(void **)((uintptr_t)runner + 0x98);
    if (!backend || !bridge || !aimCtrl) return "Thiếu dữ liệu trận";

    // x8 sret handled automatically by ARM64 ABI when returning MatchAiDecisionBuf by value
    using ChooseShotFn = MatchAiDecisionBuf (*)(void *backend, void *bridge, int32_t skillTier, int32_t seed, void *method);
    auto chooseFn = (ChooseShotFn)(gUnitySlide + kChooseAuthoritativeShotRVA);
    MatchAiDecisionBuf dec = chooseFn(backend, bridge, 7, (int32_t)(CFAbsoluteTimeGetCurrent() * 1000.0), nullptr);

    if (dec.speedMps <= 0.05 || dec.speedMps > 50.0) return "AI không tìm thấy cú đánh";

    using SetAzimuthFn   = void (*)(void *ctrl, double rad, void *method);
    using SetTipFn       = void (*)(void *ctrl, double a, double b, int32_t flag, void *method);
    using SetElevationFn = void (*)(void *ctrl, double deg, int32_t flag, void *method);
    using ExecShotFn     = void (*)(void *runner, double speed, int32_t instant, uintptr_t nullableZero, void *method);

    ((SetAzimuthFn)(gUnitySlide + kSetAzimuthRadRVA))(aimCtrl, dec.azimuthRad, nullptr);
    ((SetTipFn)(gUnitySlide + kSetTipOffsetRVA))(aimCtrl, dec.tipOffsetA, dec.tipOffsetB, 1, nullptr);
    ((SetElevationFn)(gUnitySlide + kSetElevationDegRVA))(aimCtrl, dec.elevationDeg * (3.14159265358979323846 / 180.0), 1, nullptr);
    ((ExecShotFn)(gUnitySlide + kExecuteShotProgrammaticallyRVA))(runner, dec.speedMps, 0, 0, nullptr);
    return "Đã bắn Auto!";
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
- (void)longAimChanged:(UISwitch *)sender { gLongAim.store(sender.on, std::memory_order_relaxed); }
- (void)autoPlayChanged:(UISwitch *)sender { gAutoPlay.store(sender.on, std::memory_order_relaxed); }
- (void)shootNowTapped {
    void *runner = GetActiveMatchRunner();
    const char *msg = ExecuteAiShotOnRunner(runner);
    self.statusLabel.text = [NSString stringWithUTF8String:msg];
}
- (void)toggle { self.panel.hidden = !self.panel.hidden; }
- (void)drag:(UIPanGestureRecognizer *)g {
    UIView *v=g.view, *parent=v.superview; CGPoint delta=[g translationInView:parent];
    CGPoint c=v.center; c.x=MAX(24,MIN(parent.bounds.size.width-24,c.x+delta.x)); c.y=MAX(24,MIN(parent.bounds.size.height-24,c.y+delta.y)); v.center=c; [g setTranslation:CGPointZero inView:parent];
}
- (void)tick {
    [self attach];
    bool needAim = gLongAim.load(std::memory_order_relaxed);
    bool needAuto = gAutoPlay.load(std::memory_order_relaxed);
    if (!needAim && !needAuto) return;

    void *runner = GetActiveMatchRunner();
    if (!runner) {
        self.statusLabel.text = @"Trạng thái: Chưa vào trận";
        return;
    }
    if (needAim) {
        *(int32_t *)((uintptr_t)runner + 0x55c) = 3; // FullTrajectory
    }
    if (needAuto) {
        double now = CFAbsoluteTimeGetCurrent();
        if (now - gLastShotTime >= 2.5 && CanRunnerSubmitShot(runner)) {
            gLastShotTime = now;
            const char *msg = ExecuteAiShotOnRunner(runner);
            self.statusLabel.text = [NSString stringWithUTF8String:msg];
        } else {
            self.statusLabel.text = @"Đã kết nối trận (chờ lượt)";
        }
    } else {
        self.statusLabel.text = @"Đã kết nối trận (Aim ON)";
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

    self.panel=[[UIView alloc] initWithFrame:CGRectMake(76,100,250,195)];
    self.panel.backgroundColor=[UIColor colorWithWhite:0.12 alpha:0.95];
    self.panel.layer.cornerRadius=12;
    self.panel.hidden=YES;

    NSArray *titles=@[@"Đường ngắm dài", @"Tự động chơi (Auto)"];
    for (NSUInteger i=0;i<titles.count;i++) {
        UILabel *l=[[UILabel alloc] initWithFrame:CGRectMake(12,12+i*48,170,36)];
        l.text=titles[i]; l.textColor=UIColor.whiteColor; l.font=[UIFont systemFontOfSize:14];
        [self.panel addSubview:l];
        UISwitch *s=[[UISwitch alloc] initWithFrame:CGRectMake(188,14+i*48,0,0)];
        if (i == 0) {
            s.on=gLongAim.load(std::memory_order_relaxed);
            [s addTarget:self action:@selector(longAimChanged:) forControlEvents:UIControlEventValueChanged];
        } else {
            s.on=gAutoPlay.load(std::memory_order_relaxed);
            [s addTarget:self action:@selector(autoPlayChanged:) forControlEvents:UIControlEventValueChanged];
        }
        [self.panel addSubview:s];
    }

    UIButton *shootBtn=[UIButton buttonWithType:UIButtonTypeSystem];
    shootBtn.frame=CGRectMake(12,114,226,36);
    shootBtn.backgroundColor=[UIColor colorWithRed:0.15 green:0.55 blue:0.95 alpha:1.0];
    shootBtn.layer.cornerRadius=8;
    [shootBtn setTitle:@"Bắn Auto 1 phát (Test)" forState:UIControlStateNormal];
    [shootBtn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [shootBtn addTarget:self action:@selector(shootNowTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:shootBtn];

    self.statusLabel=[[UILabel alloc] initWithFrame:CGRectMake(12,158,226,26)];
    self.statusLabel.text=@"Sẵn sàng (IL2CPP)";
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
