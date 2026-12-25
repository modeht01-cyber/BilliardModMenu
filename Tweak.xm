#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <dlfcn.h>
#include <atomic>
#include <stdint.h>
#include <string.h>

// UnityFramework __TEXT vmaddr is 0 in the inspected arm64 binary.
static constexpr uintptr_t kBuildTrimmedPathRVA = 0x203A030;
static std::atomic_bool gLongAim(false);
static bool gHookInstalled = false;
// The body consumes x0, x1 and s0-s2; its caller does not set x2 as MethodInfo.
// Preserve x2 as an opaque argument without claiming its meaning.
using BuildTrimmedPathFn = int (*)(void *, void *, float, float, float, void *);
static BuildTrimmedPathFn originalBuildTrimmedPath = nullptr;
static int hookedBuildTrimmedPath(void *self, void *points, float startTrim,
                                  float maxLength, float yHeight, void *opaqueX2) {
    if (gLongAim.load(std::memory_order_relaxed) && maxLength < 100.0f)
        maxLength = 100.0f;
    return originalBuildTrimmedPath(self, points, startTrim, maxLength, yHeight, opaqueX2);
}
static void TryInstallHook(void) {
    if (gHookInstalled) return;
    for (uint32_t i = 0; i < _dyld_image_count(); ++i) {
        const char *name = _dyld_get_image_name(i);
        if (!name || !strstr(name, "UnityFramework.framework/UnityFramework")) continue;
        uintptr_t target = (uintptr_t)_dyld_get_image_vmaddr_slide(i) + kBuildTrimmedPathRVA;
        // Refuse an unfamiliar build instead of hooking a stale RVA.
        static const unsigned char expected[] = {0xeb, 0x2b, 0xbb, 0x6d, 0xe9, 0x23, 0x01, 0x6d, 0xf6, 0x57, 0x02, 0xa9, 0xf4, 0x4f, 0x03, 0xa9};
        if (memcmp((const void *)target, expected, sizeof(expected)) != 0) return;
        using MSHookFn = void (*)(void *, void *, void **);
        MSHookFn hookFn = (MSHookFn)dlsym(RTLD_DEFAULT, "MSHookFunction");
        if (!hookFn) return;
        hookFn((void *)target, (void *)&hookedBuildTrimmedPath,
               (void **)&originalBuildTrimmedPath);
        gHookInstalled = originalBuildTrimmedPath != nullptr;
        return;
    }
}

@interface BilliardMenu : NSObject
@property(nonatomic,strong) UIButton *button;
@property(nonatomic,strong) UIView *panel;
+ (instancetype)shared;
- (void)attach;
@end
@implementation BilliardMenu
+ (instancetype)shared { static BilliardMenu *m; static dispatch_once_t once; dispatch_once(&once, ^{ m=[BilliardMenu new]; }); return m; }
- (void)longAimChanged:(UISwitch *)sender { gLongAim.store(sender.on, std::memory_order_relaxed); }
- (void)toggle { self.panel.hidden = !self.panel.hidden; }
- (void)drag:(UIPanGestureRecognizer *)g {
    UIView *v=g.view, *parent=v.superview; CGPoint delta=[g translationInView:parent];
    CGPoint c=v.center; c.x=MAX(24,MIN(parent.bounds.size.width-24,c.x+delta.x)); c.y=MAX(24,MIN(parent.bounds.size.height-24,c.y+delta.y)); v.center=c; [g setTranslation:CGPointZero inView:parent];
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
    self.panel=[[UIView alloc] initWithFrame:CGRectMake(76,100,240,145)]; self.panel.backgroundColor=[UIColor colorWithWhite:0.12 alpha:0.95]; self.panel.layer.cornerRadius=12; self.panel.hidden=YES;
    NSArray *titles=@[@"Đường ngắm dài", @"Tự động chơi"];
    for (NSUInteger i=0;i<titles.count;i++) { UILabel *l=[[UILabel alloc] initWithFrame:CGRectMake(12,12+i*52,160,40)]; l.text=titles[i]; l.textColor=UIColor.whiteColor; l.font=[UIFont systemFontOfSize:15]; [self.panel addSubview:l]; UISwitch *s=[[UISwitch alloc] initWithFrame:CGRectMake(180,18+i*52,0,0)]; if (i == 0) { s.on=gLongAim.load(std::memory_order_relaxed); [s addTarget:self action:@selector(longAimChanged:) forControlEvents:UIControlEventValueChanged]; } else { s.enabled=NO; } [self.panel addSubview:s]; }
    UILabel *status=[[UILabel alloc] initWithFrame:CGRectMake(12,112,210,22)]; status.text=@"Tự động chơi: chưa xác minh"; status.textColor=UIColor.lightGrayColor; status.font=[UIFont systemFontOfSize:12]; [self.panel addSubview:status];
    [window addSubview:self.panel]; [window addSubview:self.button];
}
@end
%ctor { dispatch_async(dispatch_get_main_queue(), ^{ TryInstallHook(); [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *timer) { TryInstallHook(); [[BilliardMenu shared] attach]; if (gHookInstalled && [BilliardMenu shared].button.superview) [timer invalidate]; }]; [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){ [[BilliardMenu shared] attach]; }]; [[BilliardMenu shared] attach]; }); }
