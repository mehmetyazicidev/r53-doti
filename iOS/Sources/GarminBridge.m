#import "GarminBridge.h"
#import <ConnectIQ/ConnectIQ.h>
static NSString * const Scheme = @"r53watch-match";
static NSString * const AppID = @"b77f888b-2f8e-4178-9b0f-3e1f603d6902";
static NSString * const StoreID = @"5fa8ad06-7915-4eaa-b8bb-59acaabf579c";
static NSString * const SavedDeviceKey = @"r53.doti.savedDevice";
@interface GarminBridge () <IQDeviceEventDelegate, IQAppMessageDelegate, IQUIOverrideDelegate>
@property(nonatomic,strong) IQDevice *device;
@property(nonatomic,strong) IQApp *app;
@property(nonatomic) NSUInteger generation;
@property(nonatomic) BOOL selecting;
@property(nonatomic,strong) IQDevice *candidate;
@property(nonatomic) NSTimeInterval deadline;
@property(nonatomic) BOOL ready;
@end
@implementation GarminBridge
- (BOOL)hasSavedDevice {
    return self.device != nil;
}
- (void)saveDevice:(IQDevice *)device {
    if (!device.uuid) return;
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[@"uuid"] = device.uuid.UUIDString;
    if (device.modelName.length) info[@"modelName"] = device.modelName;
    if (device.friendlyName.length) info[@"friendlyName"] = device.friendlyName;
    if (device.partNumber.length) info[@"partNumber"] = device.partNumber;
    [[NSUserDefaults standardUserDefaults] setObject:info forKey:SavedDeviceKey];
}
- (nullable IQDevice *)loadSavedDevice {
    NSDictionary *info = [[NSUserDefaults standardUserDefaults] dictionaryForKey:SavedDeviceKey];
    NSString *uuidString = info[@"uuid"];
    if (![uuidString isKindOfClass:NSString.class]) return nil;
    NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:uuidString];
    if (!uuid) return nil;
    NSString *model = [info[@"modelName"] isKindOfClass:NSString.class] ? info[@"modelName"] : @"Garmin";
    NSString *friendly = [info[@"friendlyName"] isKindOfClass:NSString.class] ? info[@"friendlyName"] : model;
    NSString *part = [info[@"partNumber"] isKindOfClass:NSString.class] ? info[@"partNumber"] : nil;
    if (part.length) {
        return [IQDevice deviceWithId:uuid modelName:model friendlyName:friendly partNumber:part];
    }
    return [IQDevice deviceWithId:uuid modelName:model friendlyName:friendly];
}
- (void)attachDevice:(IQDevice *)device detail:(NSString *)detail {
    self.device = device;
    NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:AppID];
    self.app = [IQApp appWithUUID:uuid storeUuid:[[NSUUID alloc] initWithUUIDString:StoreID] device:self.device];
    [self report:NO detail:detail];
    [[ConnectIQ sharedInstance] registerForDeviceEvents:self.device delegate:self];
    if ([[ConnectIQ sharedInstance] getDeviceStatus:self.device] == IQDeviceStatus_Connected) {
        [self deviceCharacteristicsDiscovered:self.device];
    }
}
- (void)initializeSDK {
    [[ConnectIQ sharedInstance] initializeWithUrlScheme:Scheme uiOverrideDelegate:self];
    IQDevice *saved = [self loadSavedDevice];
    if (saved) {
        [self attachDevice:saved detail:@"Kayıtlı saat bağlanıyor…"];
    }
}
- (void)report:(BOOL)ready detail:(NSString *)detail { self.ready=ready; if(self.onStatus) self.onStatus(ready,detail); }
- (void)selectDevice {
    self.generation++; self.selecting=YES; self.candidate=nil;
    self.deadline=NSProcessInfo.processInfo.systemUptime + 90;
    NSUInteger request=self.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 90*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if(request==self.generation && (self.selecting || self.candidate)) [self expireSelection];
    });
    [[ConnectIQ sharedInstance] unregisterForAllAppMessages:self];
    [[ConnectIQ sharedInstance] unregisterForAllDeviceEvents:self];
    self.device=nil; self.app=nil; [self report:NO detail:@"Garmin Connect üzerinden tek saat seçin."];
    [[ConnectIQ sharedInstance] showConnectIQDeviceSelection];
}
- (void)needsToInstallConnectMobile { dispatch_async(dispatch_get_main_queue(), ^{ self.selecting=NO; [self report:NO detail:@"Garmin Connect gerekli. Otomatik kurulum yapılmadı."]; }); }
- (BOOL)handleSelectionURL:(NSURL *)url source:(NSString *)source {
    if(!self.selecting) return NO;
    self.selecting=NO;
    if(NSProcessInfo.processInfo.systemUptime >= self.deadline) { [self expireSelection]; return NO; }
    if(![url.scheme isEqualToString:Scheme] || (source != nil && ![source isEqualToString:IQGCMBundle])) {
        [self report:NO detail:@"Dönüş adresi veya kaynak uygulama Garmin ile eşleşmedi."];
        return NO;
    }
    NSArray *selected=[[ConnectIQ sharedInstance] parseDeviceSelectionResponseFromURL:url];
    if(selected.count!=1 || ![selected.firstObject isKindOfClass:IQDevice.class]) {
        [self report:NO detail:selected.count ? @"Yalnız bir Garmin saati seçin." : @"Garmin Connect cihaz bilgisi göndermedi. Saatin Garmin Connect’te bağlı olduğunu kontrol edin."];
        return NO;
    }
    IQDevice *device=selected.firstObject;
    if(!device.uuid || !(device.friendlyName.length || device.modelName.length)) {
        [self report:NO detail:@"Saat adı veya kimliği eksik. Yeniden seçin."]; return NO;
    }
    self.candidate=device;
    [self report:NO detail:@"Yalnız tanıdığınız kendi saatinizi seçin. Bu seçim kullanıcı kimliği kanıtı değildir."];
    return YES;
}
- (NSString *)candidateName {
    return self.candidate.friendlyName.length ? self.candidate.friendlyName : self.candidate.modelName;
}
- (void)expireSelection {
    self.selecting=NO; self.candidate=nil;
    [self report:NO detail:@"Saat seçiminin süresi doldu. Yeniden seçin."];
}
- (void)checkSelectionReturn {
    if(!self.selecting) return;
    NSUInteger request=self.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if(request==self.generation && self.selecting)
            [self report:NO detail:@"Garmin Connect’ten seçim yanıtı gelmedi. Yeniden deneyin."];
    });
}
- (void)confirmCandidate:(BOOL)accept {
    if(!self.candidate) return;
    if(NSProcessInfo.processInfo.systemUptime >= self.deadline) { [self expireSelection]; return; }
    IQDevice *device=self.candidate;
    self.candidate=nil;
    if(!accept) { [self report:NO detail:@"Saat seçimi iptal edildi."]; return; }
    [self saveDevice:device];
    [self attachDevice:device detail:@"Saat seçildi. Bluetooth hazırlığı bekleniyor."];
}
- (BOOL)matches:(IQDevice *)d { return self.device && [d.uuid isEqual:self.device.uuid]; }
- (void)deviceStatusChanged:(IQDevice *)device status:(IQDeviceStatus)status {
    dispatch_async(dispatch_get_main_queue(), ^{
        if(![self matches:device]) return;
        if(status!=IQDeviceStatus_Connected) { self.generation++; [[ConnectIQ sharedInstance] unregisterForAllAppMessages:self]; [self report:NO detail:@"Bluetooth bağlantısı yok veya hazırlanıyor."]; }
        else if(!self.ready) [self report:NO detail:@"Saatin BLE servisleri hazırlanıyor."];
    });
}
- (void)refreshStatus {
    if (!self.device || !self.app || self.selecting || self.candidate) return;
    if ([[ConnectIQ sharedInstance] getDeviceStatus:self.device]!=IQDeviceStatus_Connected) {
        [self report:NO detail:@"Saat bağlantısı bekleniyor. Garmin Connect’i kontrol et."];return;
    }
    [self deviceCharacteristicsDiscovered:self.device];
}
- (void)deviceCharacteristicsDiscovered:(IQDevice *)device {
    dispatch_async(dispatch_get_main_queue(), ^{
        if(![self matches:device] || [[ConnectIQ sharedInstance] getDeviceStatus:device]!=IQDeviceStatus_Connected) return;
        NSUInteger g=++self.generation; IQApp *app=self.app;
        [[ConnectIQ sharedInstance] getAppStatus:app completion:^(IQAppStatus *status){
            dispatch_async(dispatch_get_main_queue(), ^{
                if(g!=self.generation || self.app!=app || [[ConnectIQ sharedInstance] getDeviceStatus:device]!=IQDeviceStatus_Connected) return;
                if(!status || !status.isInstalled) { [self report:NO detail:@"R53 Doti saatte bulunamadı veya yanıt vermedi."]; return; }
                // USB builds can lack a store version. This only opens the
                // transport. A matching live P20 challenge gates all decisions.
                if (!self.ready) {
                    [[ConnectIQ sharedInstance] unregisterForAllAppMessages:self];
                    [[ConnectIQ sharedInstance] registerForAppMessages:app delegate:self];
                }
                [self report:YES detail:[NSString stringWithFormat:@"%@ · Garmin dahili sürüm %u",device.friendlyName ?: @"Garmin bağlı",(unsigned)status.version]];
            });
        }];
    });
}
- (void)receivedMessage:(id)message fromApp:(IQApp *)app {
    dispatch_async(dispatch_get_main_queue(), ^{
        if(!self.ready || [[ConnectIQ sharedInstance] getDeviceStatus:self.device]!=IQDeviceStatus_Connected || ![app.uuid isEqual:self.app.uuid] || ![self matches:app.device] || ![message isKindOfClass:NSDictionary.class]) return;
        if(self.onMessage) self.onMessage(message);
    });
}
- (void)sendProbe:(NSDictionary *)packet completion:(void(^)(NSString * _Nullable))completion {
    if (![packet[@"kind"] isEqual:@"onceProbe"] || !self.ready || !self.app ||
        [[ConnectIQ sharedInstance] getDeviceStatus:self.device]!=IQDeviceStatus_Connected) {
        completion(@"Saat bağlantısı yok"); return;
    }
    IQApp *target=self.app;
    [[ConnectIQ sharedInstance] sendMessage:packet toApp:target progress:nil completion:^(IQSendMessageResult result){
        dispatch_async(dispatch_get_main_queue(), ^{
            if (target!=self.app || !self.ready) {completion(@"Saat bağlantısı değişti");return;}
            switch (result) {
                case IQSendMessageResult_Success: completion(nil);break;
                case IQSendMessageResult_Failure_DeviceIsBusy: completion(@"Saat meşgul");break;
                case IQSendMessageResult_Failure_AppNotFound: completion(@"R53 Doti bulunamadı");break;
                case IQSendMessageResult_Failure_DeviceNotAvailable: completion(@"Saat erişilemiyor");break;
                case IQSendMessageResult_Failure_Timeout: completion(@"Aktarım zaman aşımı");break;
                default: completion([NSString stringWithFormat:@"Garmin aktarım hatası %ld",(long)result]);
            }
        });
    } isTransient:NO];
}
- (void)sendPacket:(NSDictionary *)packet completion:(void(^)(BOOL))completion {
    if(!self.ready || !self.app || [[ConnectIQ sharedInstance] getDeviceStatus:self.device]!=IQDeviceStatus_Connected) { completion(NO); return; }
    NSUInteger g=self.generation;
    [[ConnectIQ sharedInstance] sendMessage:packet toApp:self.app progress:nil completion:^(IQSendMessageResult result){
        dispatch_async(dispatch_get_main_queue(), ^{ completion(g==self.generation && self.ready && result==IQSendMessageResult_Success); });
    } isTransient:!([packet[@"v"] isEqual:@20] || ([packet[@"v"] isEqual:@12] &&
        [packet[@"kind"] isEqual:@"detail"]) || ([packet[@"v"] isEqual:@14] && ([packet[@"kind"] isEqual:@"permission"] || [packet[@"kind"] isEqual:@"check"])))];
}
@end
