@interface TripArea : NSObject
- (void)check:(void (^)(int))reply;
- (void)cancel;
@end
