#import "ProductivityNetworkMonitor.h"
#import <Network/Network.h>

@implementation ProductivityNetworkMonitor {
    nw_path_monitor_t _monitor;
    dispatch_queue_t _queue;
    ProductivityNetworkChange _handler;
    BOOL _started;
    BOOL _available;
    BOOL _metered;
    uint32_t _interfaceTypes;
}

- (instancetype)initWithChangeHandler:(ProductivityNetworkChange)handler {
    self = [super init];
    _handler = [handler copy];
    _queue = dispatch_queue_create("com.moonlight.productivity.network", DISPATCH_QUEUE_SERIAL);
    _monitor = nw_path_monitor_create();
    return self;
}

- (void)start {
    @synchronized (self) {
        if (_started) {
            return;
        }
        _started = YES;
    }
    __weak typeof(self) weakSelf = self;
    nw_path_monitor_set_update_handler(_monitor, ^(nw_path_t path) {
        BOOL available = nw_path_get_status(path) == nw_path_status_satisfied;
        BOOL metered = nw_path_is_expensive(path);
        uint32_t interfaces = 0;
        if (nw_path_uses_interface_type(path, nw_interface_type_wifi)) interfaces |= 1u << 0;
        if (nw_path_uses_interface_type(path, nw_interface_type_cellular)) interfaces |= 1u << 1;
        if (nw_path_uses_interface_type(path, nw_interface_type_wired)) interfaces |= 1u << 2;
        if (nw_path_uses_interface_type(path, nw_interface_type_loopback)) interfaces |= 1u << 3;
        if (nw_path_uses_interface_type(path, nw_interface_type_other)) interfaces |= 1u << 4;
        ProductivityNetworkMonitor *strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        @synchronized (strongSelf) {
            strongSelf->_available = available;
            strongSelf->_metered = metered;
            strongSelf->_interfaceTypes = interfaces;
        }
        if (strongSelf->_handler != nil) {
            strongSelf->_handler(available, metered, interfaces);
        }
    });
    // NWPathMonitor callbacks stay on their own serial queue. UI clients must
    // dispatch to the main thread before touching views or stream state.
    nw_path_monitor_set_queue(_monitor, _queue);
    nw_path_monitor_start(_monitor);
}

- (void)stop {
    @synchronized (self) {
        if (!_started) {
            return;
        }
        _started = NO;
    }
    nw_path_monitor_cancel(_monitor);
    _monitor = nil;
    _handler = nil;
}

- (BOOL)available {
    @synchronized (self) {
        return _available;
    }
}

- (BOOL)metered {
    @synchronized (self) {
        return _metered;
    }
}

- (uint32_t)interfaceTypes {
    @synchronized (self) {
        return _interfaceTypes;
    }
}

- (void)dealloc {
    [self stop];
}

@end
