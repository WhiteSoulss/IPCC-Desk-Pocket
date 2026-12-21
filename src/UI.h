#include "Base.h"
@class UIView, UIColor,UIFont,UIAlertAction, UIWindowScene, UIViewController;
@protocol UIApplicationDelegate @end
@protocol UISceneDelegate @end
@protocol UIWindowSceneDelegate <UISceneDelegate> @end
@interface UIResponder:NSObject @end
@interface UIColor:NSObject
+ (instancetype)systemGroupedBackgroundColor; + (instancetype)secondarySystemGroupedBackgroundColor;
+ (instancetype)systemBlueColor; + (instancetype)systemGreenColor;
+ (instancetype)secondaryLabelColor; + (instancetype)labelColor; + (instancetype)whiteColor;
+ (instancetype)systemOrangeColor;
+ (instancetype)colorWithRed:(double)r green:(double)g blue:(double)b alpha:(double)a;
- (instancetype)colorWithAlphaComponent:(double)a;
@end
@interface UIFont:NSObject
+ (instancetype)systemFontOfSize:(double)n weight:(double)w;
+ (instancetype)monospacedDigitSystemFontOfSize:(double)n weight:(double)w;
@end
@interface CALayer:NSObject
@property double cornerRadius;
@end
@interface UIView:UIResponder
- (void)setNeedsLayout;
@property Rect frame;
@property(readonly)Rect bounds;
@property(readonly)Insets safeAreaInsets;
@property(strong) UIColor *backgroundColor;
@property(readonly) CALayer *layer;
@property(getter=isHidden) BOOL hidden;
@property double alpha;
- (void)addSubview:(UIView*)v;
@end
@interface UIScrollView:UIView
@property Size contentSize;
@property I contentInsetAdjustmentBehavior;
@end
@interface UILabel:UIView
@property(copy) NSString *text;
@property(strong) UIColor *textColor;
@property(strong) UIFont *font;
@property I numberOfLines;
@property BOOL adjustsFontSizeToFitWidth;
@property double minimumScaleFactor;
@property I textAlignment;
@end
@interface UIControl:UIView
@property(getter=isEnabled) BOOL enabled;
- (void)addTarget:(id)t action:(SEL)a forControlEvents:(U)e;
@end
@interface UISegmentedControl:UIControl
- (instancetype)initWithItems:(NSArray*)items;
@property I selectedSegmentIndex;
@end
@interface UISwitch:UIControl
@property(getter=isOn) BOOL on;
@end
@interface UIButton:UIControl
+ (instancetype)buttonWithType:(I)t;
@property(readonly) UILabel *titleLabel;
- (void)setTitle:(NSString*)title forState:(U)s;
- (void)setTitleColor:(UIColor*)color forState:(U)s;
@end
@interface UIViewController:UIResponder
@property(strong) UIView *view;
@property(readonly)UIViewController *presentedViewController;
- (void)viewDidLoad; - (void)viewDidLayoutSubviews;
- (void)presentViewController:(UIViewController*)c animated:(BOOL)a completion:(void(^)(void))b;
@end
@interface UIWindow:UIView
- (instancetype)initWithWindowScene:(UIWindowScene*)s;
@property(strong)UIViewController *rootViewController;
- (void)makeKeyAndVisible;
@end
@interface UIApplication:UIResponder
+ (instancetype)sharedApplication;
- (I)applicationState;
@end
@interface UIAlertController:UIViewController
+ (instancetype)alertControllerWithTitle:(NSString*)s message:(NSString*)m preferredStyle:(I)t;
- (void)addAction:(UIAlertAction*)action;
@end
@interface UIAlertAction:NSObject
+ (instancetype)actionWithTitle:(NSString*)title style:(I)s handler:(void(^)(UIAlertAction*))handler;
@end
@interface NSTimer:NSObject
+ (instancetype)scheduledTimerWithTimeInterval:(double)seconds repeats:(BOOL)r block:(void(^)(NSTimer*))block;
- (void)invalidate;
@end
extern int UIApplicationMain(int argc,char **argv,NSString *principal,NSString *delegate);
