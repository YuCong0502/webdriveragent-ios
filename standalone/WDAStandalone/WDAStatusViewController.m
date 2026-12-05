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

@end

@implementation WDAStatusViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    [self setupBackground];
    [self setupContent];
    [self refreshAddresses];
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

        [hintLabel.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [hintLabel.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-28],
    ]];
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
