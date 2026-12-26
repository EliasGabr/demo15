#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Appends one already-formatted line to Documents/Demo.log (and mirrors it
/// to the console).
void DemoLog(NSString *line);

/// Appends a timestamped, "[rc] "-tagged diagnostic line to
/// Documents/Demo.log.  Used in place of NSLog for the RemoteCall path so the
/// device log captures every stage without a debugger attached.
void RCDemoLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

NS_ASSUME_NONNULL_END
