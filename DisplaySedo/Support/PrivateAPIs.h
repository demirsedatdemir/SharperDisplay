#ifndef PrivateAPIs_h
#define PrivateAPIs_h

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(double)refreshRate;
@property (readonly) NSUInteger width;
@property (readonly) NSUInteger height;
@property (readonly) double refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property (strong) NSArray *modes;
@property NSUInteger hiDPI;
@end

@interface CGVirtualDisplayDescriptor : NSObject
@property (strong) NSString *name;
@property NSUInteger maxPixelsWide;
@property NSUInteger maxPixelsHigh;
@property CGSize sizeInMillimeters;
@property (strong) dispatch_queue_t queue;
@property CGPoint whitePoint;
@property CGPoint redPrimary;
@property CGPoint greenPrimary;
@property CGPoint bluePrimary;
@property NSUInteger serialNum;
@property NSUInteger productID;
@property NSUInteger vendorID;
@end

@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
@property (readonly) CGDirectDisplayID displayID;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

extern CFDictionaryRef CoreDisplay_DisplayCreateInfoDictionary(CGDirectDisplayID display);

#import <IOKit/IOKitLib.h>

typedef CFTypeRef IOAVService;

extern IOAVService IOAVServiceCreateWithService(CFAllocatorRef allocator, io_service_t service) CF_RETURNS_RETAINED;
extern IOReturn IOAVServiceCopyEDID(IOAVService service, CFDataRef *edid);
extern IOReturn IOAVServiceReadI2C(IOAVService service, uint32_t chipAddress, uint32_t offset, void *outputBuffer, uint32_t outputBufferSize);
extern IOReturn IOAVServiceWriteI2C(IOAVService service, uint32_t chipAddress, uint32_t dataAddress, void *inputBuffer, uint32_t inputBufferSize);

extern int DisplayServicesGetBrightness(CGDirectDisplayID display, float *brightness);
extern int DisplayServicesSetBrightness(CGDirectDisplayID display, float brightness);
extern int DisplayServicesCanChangeBrightness(CGDirectDisplayID display);

@interface OSDManager : NSObject
+ (id)sharedManager;
- (void)showImage:(long long)img onDisplayID:(CGDirectDisplayID)display priority:(unsigned int)priority msecUntilFade:(unsigned int)msec;
- (void)showImage:(long long)img onDisplayID:(CGDirectDisplayID)display priority:(unsigned int)priority msecUntilFade:(unsigned int)msec filledChiclets:(unsigned int)filled totalChiclets:(unsigned int)total locked:(BOOL)locked;
@end

#endif
