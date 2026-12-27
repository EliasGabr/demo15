#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Queues one already-formatted line for Documents/Demo.log.  Logging is
/// asynchronous: the caller only copies the line into a preallocated ring and
/// returns; a dedicated low-priority thread performs the file I/O.  This
/// keeps kernel-critical RemoteCall threads out of the filesystem.
void DemoLog(NSString *line);

/// Queues a timestamped, "[rc] "-tagged diagnostic line for Documents/Demo.log.
/// Used in place of NSLog for the RemoteCall path: no NSLog, no synchronous
/// write(2), and no @synchronized file handle on the calling thread.
void RCDemoLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

/// Waits up to timeoutMs for queued lines to drain (best effort).
void DemoLogFlush(unsigned timeoutMs);

NS_ASSUME_NONNULL_END
