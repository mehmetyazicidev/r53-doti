#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface GarminBridge : NSObject
@property (nonatomic, copy, nullable) void (^onStatus)(BOOL ready, NSString *detail);
@property (nonatomic, copy, nullable) void (^onMessage)(NSDictionary *packet);
@property (nonatomic, readonly, nullable) NSString *candidateName;
@property (nonatomic, readonly) BOOL hasSavedDevice;
- (void)confirmCandidate:(BOOL)accept;
- (void)checkSelectionReturn;
- (void)refreshStatus;
- (void)initializeSDK;
- (void)selectDevice;
- (BOOL)handleSelectionURL:(NSURL *)url source:(nullable NSString *)source;
- (void)sendPacket:(NSDictionary *)packet completion:(void(^)(BOOL success))completion;
- (void)sendProbe:(NSDictionary *)packet completion:(void(^)(NSString * _Nullable error))completion;
@end
NS_ASSUME_NONNULL_END
