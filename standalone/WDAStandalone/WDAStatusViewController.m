/**
 * WebDriverAgent Standalone — status screen.
 * Programmatic UI (no storyboard / asset catalog): deep-navy gradient,
 * phone outline with cyan signal arcs, title, subtitle, IP:port, status.
 * IP addresses are read live via getifaddrs (Wi-Fi en0 + Tailscale utun).
 */

#import "WDAStatusViewController.h"

#import <ifaddrs.h>
#import <arpa/inet.h>
#import <net/if.h>
#import <netinet/in.h>

static const NSInteger kWDAServerPort = 8100;

@interface WDAStatusViewController ()

@property (strong, nonatomic) UILabel *statusLabel;
@property (strong, nonatomic) UILabel *addressLabel;
@property (strong, nonatomic) UIView *statusDot;
@property (strong, nonatomic) CAGradientLayer *gradientLayer;
@property (strong, nonatomic) UITextView *logTextView;
@property (strong, nonatomic) NSTimer *logTimer;

@end

@implementation WDAStatusViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    [self setupBackground];
    [self setupContent];
    [self refreshAddresses];
    [self refreshLog];
    __weak typeof(self) weakSelf = self;
    self.logTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refreshLog];
    }];
}

- (void)dealloc
{
    [self.logTimer invalidate];
}

- (void)setStatusText:(NSString *)statusText
{
    dispatch_async(dispatch_get_main_queue(), ^{
        self.statusLabel.text = statusText;
    });
}

#pragma mark - UI

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    self.gradientLayer.frame = self.view.bounds;
}

- (void)setupBackground
{
    self.view.backgroundColor = [UIColor colorWithRed:0.04 green:0.10 blue:0.18 alpha:1.0];
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.frame = self.view.bounds;
    gradient.colors = @[
        (id)[UIColor colorWithRed:0.03 green:0.09 blue:0.17 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.05 green:0.16 blue:0.28 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.03 green:0.08 blue:0.15 alpha:1.0].CGColor,
    ];
    gradient.locations = @[@0.0, @0.55, @1.0];
    [self.view.layer insertSublayer:gradient atIndex:0];
    self.gradientLayer = gradient;
}

- (void)setupContent
{
    UIColor *cyan = [UIColor colorWithRed:0.15 green:0.75 blue:0.85 alpha:1.0];
    UIColor *white = [UIColor whiteColor];
    UIColor *muted = [UIColor colorWithWhite:0.75 alpha:1.0];

    // Phone + signal arcs (drawn, matching the approved icon).
    UIView *iconView = [[UIView alloc] init];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:iconView];
    [self drawPhoneWithSignalArcsInView:iconView accentColor:cyan];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    titleLabel.text = @"WebDriverAgent";
    titleLabel.font = [UIFont boldSystemFontOfSize:30];
    titleLabel.textColor = white;
    titleLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:titleLabel];

    UILabel *subtitleLabel = [[UILabel alloc] init];
    subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    subtitleLabel.text = @"远程控制服务正在运行";
    subtitleLabel.font = [UIFont systemFontOfSize:17];
    subtitleLabel.textColor = muted;
    subtitleLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:subtitleLabel];

    // Status row: green dot + status text.
    UIView *statusRow = [[UIView alloc] init];
    statusRow.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:statusRow];

    self.statusDot = [[UIView alloc] init];
    self.statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusDot.backgroundColor = [UIColor colorWithRed:0.2 green:0.85 blue:0.4 alpha:1.0];
    self.statusDot.layer.cornerRadius = 5;
    [statusRow addSubview:self.statusDot];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.text = @"正在启动服务…";
    self.statusLabel.font = [UIFont systemFontOfSize:15];
    self.statusLabel.textColor = white;
    [statusRow addSubview:self.statusLabel];

    self.addressLabel = [[UILabel alloc] init];
    self.addressLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.addressLabel.font = [UIFont monospacedDigitSystemFontOfSize:16 weight:UIFontWeightMedium];
    self.addressLabel.textColor = cyan;
    self.addressLabel.textAlignment = NSTextAlignmentCenter;
    self.addressLabel.numberOfLines = 0;
    [self.view addSubview:self.addressLabel];

    UILabel *hintLabel = [[UILabel alloc] init];
    hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
    hintLabel.text = @"保持本页打开，不要退出 App";
    hintLabel.font = [UIFont systemFontOfSize:13];
    hintLabel.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
    hintLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:hintLabel];

    // Built-in crash / startup log viewer.
    UILabel *logHeaderLabel = [[UILabel alloc] init];
    logHeaderLabel.translatesAutoresizingMaskIntoConstraints = NO;
    logHeaderLabel.text = @"运行日志";
    logHeaderLabel.font = [UIFont boldSystemFontOfSize:13];
    logHeaderLabel.textColor = muted;
    [self.view addSubview:logHeaderLabel];

    UIButton *shareButton = [UIButton buttonWithType:UIButtonTypeSystem];
    shareButton.translatesAutoresizingMaskIntoConstraints = NO;
    [shareButton setTitle:@"分享日志" forState:UIControlStateNormal];
    shareButton.titleLabel.font = [UIFont systemFontOfSize:13];
    [shareButton setTitleColor:cyan forState:UIControlStateNormal];
    [shareButton addTarget:self action:@selector(shareLog) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:shareButton];

    self.logTextView = [[UITextView alloc] init];
    self.logTextView.translatesAutoresizingMaskIntoConstraints = NO;
    self.logTextView.editable = NO;
    self.logTextView.selectable = YES;
    self.logTextView.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.logTextView.textColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    self.logTextView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.35];
    self.logTextView.layer.cornerRadius = 8;
    self.logTextView.textContainerInset = UIEdgeInsetsMake(8, 8, 8, 8);
    self.logTextView.text = @"正在加载日志…";
    [self.view addSubview:self.logTextView];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [iconView.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [iconView.topAnchor constraintEqualToAnchor:safe.topAnchor constant:72],
        [iconView.widthAnchor constraintEqualToConstant:120],
        [iconView.heightAnchor constraintEqualToConstant:120],

        [titleLabel.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [titleLabel.topAnchor constraintEqualToAnchor:iconView.bottomAnchor constant:28],
        [titleLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:24],
        [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-24],

        [subtitleLabel.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:10],

        [statusRow.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [statusRow.topAnchor constraintEqualToAnchor:subtitleLabel.bottomAnchor constant:36],
        [statusRow.heightAnchor constraintEqualToConstant:22],

        [self.statusDot.leadingAnchor constraintEqualToAnchor:statusRow.leadingAnchor],
        [self.statusDot.centerYAnchor constraintEqualToAnchor:statusRow.centerYAnchor],
        [self.statusDot.widthAnchor constraintEqualToConstant:10],
        [self.statusDot.heightAnchor constraintEqualToConstant:10],

        [self.statusLabel.leadingAnchor constraintEqualToAnchor:self.statusDot.trailingAnchor constant:8],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:statusRow.trailingAnchor],
        [self.statusLabel.centerYAnchor constraintEqualToAnchor:statusRow.centerYAnchor],

        [self.addressLabel.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [self.addressLabel.topAnchor constraintEqualToAnchor:statusRow.bottomAnchor constant:18],
        [self.addressLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:safe.leadingAnchor constant:24],
        [self.addressLabel.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-24],

        [logHeaderLabel.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [logHeaderLabel.topAnchor constraintEqualToAnchor:self.addressLabel.bottomAnchor constant:22],

        [shareButton.centerYAnchor constraintEqualToAnchor:logHeaderLabel.centerYAnchor],
        [shareButton.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],

        [self.logTextView.topAnchor constraintEqualToAnchor:logHeaderLabel.bottomAnchor constant:8],
        [self.logTextView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [self.logTextView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
        [self.logTextView.bottomAnchor constraintEqualToAnchor:hintLabel.topAnchor constant:-12],

        [hintLabel.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [hintLabel.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-28],
    ]];
}

#pragma mark - Crash / startup log

static NSString *WDALogFilePath(void)
{
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    return [paths.firstObject stringByAppendingPathComponent:@"wda.log"];
}

/// Show the last ~40 lines of Documents/wda.log, scrolled to the bottom.
- (void)refreshLog
{
    NSString *path = WDALogFilePath();
    NSString *content = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (!content || content.length == 0) {
        self.logTextView.text = @"（暂无日志：如果 App 点开就闪退且这里一直是空的，说明 App 在启动代码运行前就死了，很可能是系统加载框架失败。请在「文件」App 里查看 WebDriverAgent 的 wda.log，或者去设置 → 隐私与安全性 → 分析与改进 → 分析数据里找 WebDriverAgent 的崩溃报告。）";
        return;
    }
    NSArray<NSString *> *lines = [content componentsSeparatedByString:@"\n"];
    if (lines.count > 40) {
        lines = [lines subarrayWithRange:NSMakeRange(lines.count - 40, 40)];
    }
    self.logTextView.text = [lines componentsJoinedByString:@"\n"];
    NSRange bottom = NSMakeRange(self.logTextView.text.length, 0);
    [self.logTextView scrollRangeToVisible:bottom];
}

/// Share the full log file (also readable in the Files app via File Sharing).
- (void)shareLog
{
    NSString *path = WDALogFilePath();
    NSURL *url = [NSURL fileURLWithPath:path];
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    vc.popoverPresentationController.sourceView = self.view;
    vc.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:vc animated:YES completion:nil];
}

/// Draw a phone outline with three radiating signal arcs above it.
- (void)drawPhoneWithSignalArcsInView:(UIView *)view accentColor:(UIColor *)accent
{
    // Phone body.
    UIView *phone = [[UIView alloc] init];
    phone.translatesAutoresizingMaskIntoConstraints = NO;
    phone.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    phone.layer.borderColor = accent.CGColor;
    phone.layer.borderWidth = 2.0;
    phone.layer.cornerRadius = 14;
    [view addSubview:phone];

    // Screen dot (home indicator).
    UIView *homeDot = [[UIView alloc] init];
    homeDot.translatesAutoresizingMaskIntoConstraints = NO;
    homeDot.backgroundColor = accent;
    homeDot.layer.cornerRadius = 3;
    [phone addSubview:homeDot];

    // Signal arcs (three concentric arcs above the phone).
    CAShapeLayer *arcs = [CAShapeLayer layer];
    arcs.strokeColor = accent.CGColor;
    arcs.fillColor = UIColor.clearColor.CGColor;
    arcs.lineWidth = 3.0;
    arcs.lineCap = kCALineCapRound;
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGPoint center = CGPointMake(60, 108);
    for (NSNumber *r in @[@22, @34, @46]) {
        [path addArcWithCenter:center radius:r.floatValue startAngle:-M_PI * 0.78 endAngle:-M_PI * 0.22 clockwise:YES];
    }
    arcs.path = path.CGPath;
    [view.layer addSublayer:arcs];

    [NSLayoutConstraint activateConstraints:@[
        [phone.centerXAnchor constraintEqualToAnchor:view.centerXAnchor],
        [phone.bottomAnchor constraintEqualToAnchor:view.bottomAnchor constant:-8],
        [phone.widthAnchor constraintEqualToConstant:52],
        [phone.heightAnchor constraintEqualToConstant:88],
        [homeDot.centerXAnchor constraintEqualToAnchor:phone.centerXAnchor],
        [homeDot.bottomAnchor constraintEqualToAnchor:phone.bottomAnchor constant:-8],
        [homeDot.widthAnchor constraintEqualToConstant:6],
        [homeDot.heightAnchor constraintEqualToConstant:6],
    ]];
}

#pragma mark - Addresses

/// Read live IPv4 addresses (Wi-Fi en0 + Tailscale/VPN utun) and show them.
- (void)refreshAddresses
{
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSString *wifiIP = [self ipv4AddressForInterfacePrefix:@"en"];
    if (wifiIP) {
        [lines addObject:[NSString stringWithFormat:@"%@:%ld", wifiIP, (long)kWDAServerPort]];
    }
    NSString *tunIP = [self ipv4AddressForInterfacePrefix:@"utun"];
    if (tunIP && ![tunIP isEqualToString:wifiIP]) {
        [lines addObject:[NSString stringWithFormat:@"%@:%ld", tunIP, (long)kWDAServerPort]];
    }
    if (lines.count == 0) {
        NSString *anyIP = [self ipv4AddressForInterfacePrefix:nil];
        if (anyIP) {
            [lines addObject:[NSString stringWithFormat:@"%@:%ld", anyIP, (long)kWDAServerPort]];
        }
    }
    if (lines.count == 0) {
        [lines addObject:[NSString stringWithFormat:@"localhost:%ld", (long)kWDAServerPort]];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        self.addressLabel.text = [lines componentsJoinedByString:@"\n"];
    });
}

/// First non-loopback IPv4 address whose interface name starts with prefix
/// (nil prefix = any interface). Returns nil if none found.
- (nullable NSString *)ipv4AddressForInterfacePrefix:(nullable NSString *)prefix
{
    struct ifaddrs *addrs = NULL;
    if (getifaddrs(&addrs) != 0) {
        return nil;
    }
    NSString *result = nil;
    for (struct ifaddrs *cursor = addrs; cursor != NULL; cursor = cursor->ifa_next) {
        if (cursor->ifa_addr == NULL || cursor->ifa_addr->sa_family != AF_INET) {
            continue;
        }
        if ((cursor->ifa_flags & IFF_LOOPBACK) != 0) {
            continue;
        }
        NSString *name = [NSString stringWithUTF8String:cursor->ifa_name];
        if (prefix && ![name hasPrefix:prefix]) {
            continue;
        }
        char buffer[INET_ADDRSTRLEN];
        struct sockaddr_in *addr = (struct sockaddr_in *)cursor->ifa_addr;
        if (inet_ntop(AF_INET, &addr->sin_addr, buffer, sizeof(buffer))) {
            result = [NSString stringWithUTF8String:buffer];
            break;
        }
    }
    freeifaddrs(addrs);
    return result;
}

@end
