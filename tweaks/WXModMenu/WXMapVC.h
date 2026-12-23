#import <UIKit/UIKit.h>
#import <MapKit/MapKit.h>
#import <CoreLocation/CoreLocation.h>

@interface WXMapVC : UIViewController
@property (nonatomic, copy) void (^onLocationPicked)(CLLocationCoordinate2D coord, NSString *name);
@end
