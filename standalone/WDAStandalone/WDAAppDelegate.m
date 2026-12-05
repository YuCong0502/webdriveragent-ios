/**
 * WebDriverAgent Standalone — AppDelegate.
 *
 * On launch this app:
 *   1. Shows a status UI (navy/cyan, phone + signal arcs, IP:port).
 *   2. Starts the WebDriverAgent HTTP server (FBWebServer, port 8100) and
 *      keeps the app alive. No Xcode test session is needed — tapping the
 *      icon is enough.
 *
 * Crash log (built-in diagnostics):
 *   Every launch appends timestamped lines to Documents/wda.log, and an
 *   uncaught-exception handler plus signal handlers append a crash report
 *   (exception / signal + backtrace) before the app dies. The log file is
 *   exposed via iTunes File Sharing (UIFileSharingEnabled) so it can be
 *   read in the Files app even if the app never stays open, and the status
 *   screen shows the log tail live. If the log file is missing/empty after
 *   a bounce, the app died before main() ran (dyld / framework load
 *   failure) — that itself is the diagnosis.
 *
 * Implementation note: FBWebServer.startServing blocks on the main run loop
 * (it pumps [NSRunLoop mainRunLoop] until shutdown). That is the same call
 * the XCTest testRunner makes. We dispatch it to the main queue after
 * didFinishLaunching returns, so the app finishes launching normally first
 * and the UI is visible; startServing then takes over pumping the run loop,
 * which keeps the UI responsive and the HTTP server running.
 */

#import "WDAAppDelegate.h"
#import "WDAStatusViewController.h"

#import <WebDriverAgentLib/FBWebServer.h>
#import <WebDriverAgentLib/FBConfiguration.h>

#import <execinfo.h>
#import <signal.h>
#import <string.h>
#import <unistd.h>
#import <fcntl.h>

#pragma mark - Built-in crash / startup log

static NSString *WDALogFilePath(void)
{
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    return [paths.firstObject stringByAppendingPathComponent:@"wda.log"];
}

static int g_wdaLogFd = -1;

static void WDALogLine(NSString *line)
{
    static dispatch_once_t once;
    static NSFileHandle *handle = nil;
    dispatch_once(&once, ^{
        NSString *path = WDALogFilePath();
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
            [[NSData data] writeToFile:path atomically:YES];
        }
        handle = [NSFileHandle fileHandleForWritingAtPath:path];
    });
    if (!handle) {
        return;
    }
    @try {
        [handle seekToEndOfFile];
        [handle writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    } @catch (NSException *e) {
        // Logging must never crash the app.
    }
}

static void WDALog(NSString *format, ...)
{
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    static NSDateFormatter *formatter = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
    });
    NSString *stamp = [formatter stringFromDate:[NSDate date]];
    WDALogLine([NSString stringWithFormat:@"[%@] %@\n", stamp, msg]);
}

/// Async-signal-safe crash dump: writes signal + backtrace to the log fd.
static void WDAWriteSignalCrash(int sig)
{
    if (g_wdaLogFd < 0) {
        return;
    }
    char buf[256];
    int n = snprintf(buf, sizeof(buf), "[CRASH] signal %d (%s)\n", sig, strsignal(sig));
    if (n > 0) {
        (void)write(g_wdaLogFd, buf, (size_t)n);
    }
    void *frames[64];
    int count = backtrace(frames, 64);
    backtrace_symbols_fd(frames, count, g_wdaLogFd);
    const char *tail = "[CRASH] end of backtrace — see Settings > Analytics for the iOS crash report\n";
    (void)write(g_wdaLogFd, tail, strlen(tail));
    fsync(g_wdaLogFd);
}

static void WDASignalHandler(int sig)
{
    WDAWriteSignalCrash(sig);
    // Restore the default handler and re-raise so iOS still records a crash.
    signal(sig, SIG_DFL);
    raise(sig);
}

static void WDAUncaughtExceptionHandler(NSException *exception)
{
    WDALog(@"[CRASH] Uncaught exception: %@ — %@", exception.name, exception.reason);
    WDALog(@"[CRASH] call stack:\n%@", [exception.callStackSymbols componentsJoinedByString:@"\n"]);
    WDALog(@"[CRASH] end — see Settings > Analytics for the iOS crash report");
    if (g_wdaLogFd >= 0) {
        fsync(g_wdaLogFd);
    }
}

static void WDAInstallCrashHandlers(void)
{
    // Open the log fd once; the signal handler writes to it directly.
    NSString *path = WDALogFilePath();
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        [[NSData data] writeToFile:path atomically:YES];
    }
    g_wdaLogFd = open(path.fileSystemRepresentation, O_WRONLY | O_APPEND | O_CREAT, 0644);
    NSSetUncaughtExceptionHandler(&WDAUncaughtExceptionHandler);
    signal(SIGABRT, &WDASignalHandler);
    signal(SIGSEGV, &WDASignalHandler);
    signal(SIGBUS, &WDASignalHandler);
    signal(SIGILL, &WDASignalHandler);
    signal(SIGFPE, &WDASignalHandler);
    signal(SIGTRAP, &WDASignalHandler);
}

@interface WDAAppDelegate () <FBWebServerDelegate>

@property (strong, nonatomic) FBWebServer *webServer;
@property (strong, nonatomic) WDAStatusViewController *statusViewController;

@end

@implementation WDAAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)launchOptions
{
    WDAInstallCrashHandlers();
    WDALog(@"=== Launch %@ (iOS %@, %@) ===",
           [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"],
           [UIDevice currentDevice].systemVersion,
           [UIDevice currentDevice].model);
    WDALog(@"App started, setting up UI");

    // Status UI first, so the user sees something immediately.
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.statusViewController = [[WDAStatusViewController alloc] init];
    self.window.rootViewController = self.statusViewController;
    [self.window makeKeyAndVisible];
    WDALog(@"UI ready");

    // Mirror the test runner's setUp (WebDriverAgentRunner/UITestingUITests.m).
    // Each call is guarded: these touch private APIs that may fail outside a
    // test session, and a failure here must not kill the app.
    @try {
        [FBConfiguration disableRemoteQueryEvaluation];
        WDALog(@"FBConfiguration disableRemoteQueryEvaluation OK");
    } @catch (NSException *e) {
        WDALog(@"FBConfiguration disableRemoteQueryEvaluation FAILED: %@ — %@", e.name, e.reason);
    }
    @try {
        [FBConfiguration configureDefaultKeyboardPreferences];
        WDALog(@"FBConfiguration configureDefaultKeyboardPreferences OK");
    } @catch (NSException *e) {
        WDALog(@"FBConfiguration configureDefaultKeyboardPreferences FAILED: %@ — %@", e.name, e.reason);
    }
    @try {
        [FBConfiguration disableApplicationUIInterruptionsHandling];
        WDALog(@"FBConfiguration disableApplicationUIInterruptionsHandling OK");
    } @catch (NSException *e) {
        WDALog(@"FBConfiguration disableApplicationUIInterruptionsHandling FAILED: %@ — %@", e.name, e.reason);
    }
    @try {
        [FBConfiguration disableScreenRecordings];
        WDALog(@"FBConfiguration disableScreenRecordings OK");
    } @catch (NSException *e) {
        WDALog(@"FBConfiguration disableScreenRecordings FAILED: %@ — %@", e.name, e.reason);
    }
    @try {
        [FBConfiguration disableScreenshots];
        WDALog(@"FBConfiguration disableScreenshots OK");
    } @catch (NSException *e) {
        WDALog(@"FBConfiguration disableScreenshots FAILED: %@ — %@", e.name, e.reason);
    }

    self.webServer = [[FBWebServer alloc] init];
    self.webServer.delegate = self;
    WDALog(@"FBWebServer created");

    [self.statusViewController setStatusText:@"正在启动服务…"];

    // Start serving after launch completes. startServing blocks on the main
    // run loop (by design — it pumps the run loop so the UI stays alive).
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        WDALog(@"Starting FBWebServer on port 8100…");
        @try {
            [strongSelf.statusViewController setStatusText:@"服务正在运行"];
            [strongSelf.webServer startServing];
            // startServing normally never returns; if it does, the server stopped.
            WDALog(@"FBWebServer startServing returned (server stopped)");
            [strongSelf.statusViewController setStatusText:@"服务已停止"];
        } @catch (NSException *e) {
            WDALog(@"FBWebServer startServing FAILED: %@ — %@", e.name, e.reason);
            WDALog(@"call stack:\n%@", [e.callStackSymbols componentsJoinedByString:@"\n"]);
            [strongSelf.statusViewController setStatusText:[NSString stringWithFormat:@"启动失败：%@", e.reason]];
        }
    });

    return YES;
}

#pragma mark - FBWebServerDelegate

- (void)webServerDidRequestShutdown:(FBWebServer *)webServer
{
    WDALog(@"Server requested shutdown");
    [webServer stopServing];
}

@end
