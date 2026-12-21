#import <AlipaySDK/AlipaySDK.h>

static void TGPaymentEnded(NSDictionary *result) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:@"TGRechargeEnded" object:nil];
    });
}

void TGRechargePay(NSString *order) {
    [[AlipaySDK defaultService] payOrder:order fromScheme:@"tgyoualipay"
        callback:^(NSDictionary *result) { TGPaymentEnded(result); }];
}

void TGRechargeReturn(NSURL *url) {
    [[AlipaySDK defaultService] processOrderWithPaymentResult:url
        standbyCallback:^(NSDictionary *result) { TGPaymentEnded(result); }];
}
