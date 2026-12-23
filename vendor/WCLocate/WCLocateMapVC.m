#import "WCLocateMapVC.h"
#import <MapKit/MapKit.h>
#import <CoreLocation/CoreLocation.h>
#import <math.h>

static NSString * const kDomain = @"WCLocate";
static NSString * const kKeyLat = @"latitude";
static NSString * const kKeyLng = @"longitude";

// ── GCJ-02 → WGS-84 坐标转换 ────────────────────────────
// MKMapView 在国内返回的是 GCJ-02(火星坐标)，而 CLLocationManager 使用 WGS-84。
// 不转换的话，注入给微信的坐标会产生双重偏移(约 100-700m)。

static const double kPi = 3.14159265358979324;
static const double kA  = 6378245.0;
static const double kEE = 0.00669342162296594323;

static BOOL outOfChina(double lat, double lng) {
    return (lng < 72.004 || lng > 137.8347 || lat < 0.8293 || lat > 55.8271);
}

static double transformLat(double x, double y) {
    double ret = -100.0 + 2.0*x + 3.0*y + 0.2*y*y + 0.1*x*y + 0.2*sqrt(fabs(x));
    ret += (20.0*sin(6.0*x*kPi) + 20.0*sin(2.0*x*kPi)) * 2.0/3.0;
    ret += (20.0*sin(y*kPi) + 40.0*sin(y/3.0*kPi)) * 2.0/3.0;
    ret += (160.0*sin(y/12.0*kPi) + 320.0*sin(y*kPi/30.0)) * 2.0/3.0;
    return ret;
}

static double transformLon(double x, double y) {
    double ret = 300.0 + x + 2.0*y + 0.1*x*x + 0.1*x*y + 0.1*sqrt(fabs(x));
    ret += (20.0*sin(6.0*x*kPi) + 20.0*sin(2.0*x*kPi)) * 2.0/3.0;
    ret += (20.0*sin(x*kPi) + 40.0*sin(x/3.0*kPi)) * 2.0/3.0;
    ret += (150.0*sin(x/12.0*kPi) + 300.0*sin(x/20.0*kPi)) * 2.0/3.0;
    return ret;
}

static CLLocationCoordinate2D wgs84ToGcj02(CLLocationCoordinate2D coord) {
    if (outOfChina(coord.latitude, coord.longitude)) return coord;
    double dLat = transformLat(coord.longitude - 105.0, coord.latitude - 35.0);
    double dLon = transformLon(coord.longitude - 105.0, coord.latitude - 35.0);
    double radLat = coord.latitude / 180.0 * kPi;
    double magic = sin(radLat);
    magic = 1.0 - kEE * magic * magic;
    double sqrtMagic = sqrt(magic);
    dLat = (dLat * 180.0) / ((kA * (1.0 - kEE)) / (magic * sqrtMagic) * kPi);
    dLon = (dLon * 180.0) / (kA / sqrtMagic * cos(radLat) * kPi);
    return CLLocationCoordinate2DMake(coord.latitude + dLat, coord.longitude + dLon);
}

static CLLocationCoordinate2D gcj02ToWgs84(CLLocationCoordinate2D coord) {
    if (outOfChina(coord.latitude, coord.longitude)) return coord;
    CLLocationCoordinate2D wgs = coord;
    // 迭代逼近，通常 3-5 次即可收敛
    for (int i = 0; i < 5; i++) {
        CLLocationCoordinate2D gcj = wgs84ToGcj02(wgs);
        wgs = CLLocationCoordinate2DMake(
            coord.latitude + (wgs.latitude - gcj.latitude),
            coord.longitude + (wgs.longitude - gcj.longitude));
    }
    return wgs;
}

@interface WCLocateMapVC () <UISearchBarDelegate, MKMapViewDelegate, UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) MKMapView *mapView;
@property (nonatomic, strong) UISearchBar *searchBar;
@property (nonatomic, strong) UITableView *resultsTable;
@property (nonatomic, strong) NSArray<MKMapItem *> *searchResults;
@property (nonatomic, strong) UIView *bottomBar;
@property (nonatomic, strong) UILabel *coordLabel;
@property (nonatomic, strong) UIButton *confirmButton;
@property (nonatomic, assign) CLLocationCoordinate2D currentCoord;
@property (nonatomic, copy)   NSString *currentName;
@end

@implementation WCLocateMapVC

- (double)savedLatitude {
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyLat,
                                                     (__bridge CFStringRef)kDomain);
    double r = v ? [(__bridge NSNumber *)v doubleValue] : 0.0;
    if (v) CFRelease(v);
    return r;
}

- (double)savedLongitude {
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kKeyLng,
                                                     (__bridge CFStringRef)kDomain);
    double r = v ? [(__bridge NSNumber *)v doubleValue] : 0.0;
    if (v) CFRelease(v);
    return r;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"选择目标定位";
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    // ── 地图 ──
    self.mapView = [[MKMapView alloc] initWithFrame:self.view.bounds];
    self.mapView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.mapView.delegate = self;
    self.mapView.showsUserLocation = NO;
    [self.view addSubview:self.mapView];

    double lat = [self savedLatitude];
    double lng = [self savedLongitude];
    if (lat == 0.0 && lng == 0.0) {
        // 默认天安门 (GCJ-02)
        lat = 39.9087; lng = 116.3975;
        self.currentCoord = CLLocationCoordinate2DMake(lat, lng);
    } else {
        // 已存储的是 WGS-84，转为 GCJ-02 才能在 MKMapView 上正确显示
        CLLocationCoordinate2D wgs84 = CLLocationCoordinate2DMake(lat, lng);
        self.currentCoord = wgs84ToGcj02(wgs84);
    }
    MKCoordinateRegion region = MKCoordinateRegionMakeWithDistance(self.currentCoord, 500, 500);
    [self.mapView setRegion:region animated:NO];

    // ── 中心十字标 ──
    UIImageView *pin = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 32, 32)];
    pin.image = [self pinImage];
    pin.center = self.mapView.center;
    pin.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
                           UIViewAutoresizingFlexibleRightMargin |
                           UIViewAutoresizingFlexibleTopMargin |
                           UIViewAutoresizingFlexibleBottomMargin;
    [self.view addSubview:pin];

    // ── 搜索栏 ──
    self.searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 88, self.view.bounds.size.width, 44)];
    self.searchBar.delegate = self;
    self.searchBar.placeholder = @"搜索地点";
    self.searchBar.searchBarStyle = UISearchBarStyleMinimal;
    self.searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.view addSubview:self.searchBar];

    // ── 搜索结果列表 ──
    CGFloat tableY = CGRectGetMaxY(self.searchBar.frame);
    self.resultsTable = [[UITableView alloc] initWithFrame:CGRectMake(0, tableY, self.view.bounds.size.width, 200)
                                                     style:UITableViewStylePlain];
    self.resultsTable.delegate = self;
    self.resultsTable.dataSource = self;
    self.resultsTable.hidden = YES;
    self.resultsTable.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.resultsTable.layer.shadowColor = [UIColor blackColor].CGColor;
    self.resultsTable.layer.shadowOffset = CGSizeMake(0, 2);
    self.resultsTable.layer.shadowOpacity = 0.15;
    self.resultsTable.layer.shadowRadius = 4;
    [self.view addSubview:self.resultsTable];

    // ── 底部栏 ──
    UIView *bottomBar = [[UIView alloc] initWithFrame:CGRectMake(0, self.view.bounds.size.height - 130,
                                                                  self.view.bounds.size.width, 130)];
    bottomBar.backgroundColor = [[UIColor systemBackgroundColor] colorWithAlphaComponent:0.95];
    bottomBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.bottomBar = bottomBar;
    [self.view addSubview:bottomBar];

    self.coordLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, bottomBar.bounds.size.width - 32, 20)];
    self.coordLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.coordLabel.textColor = [UIColor secondaryLabelColor];
    self.coordLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self updateCoordLabel];
    [bottomBar addSubview:self.coordLabel];

    UILabel *nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 32, bottomBar.bounds.size.width - 32, 20)];
    nameLabel.tag = 999;
    nameLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    nameLabel.text = @"拖动地图调整位置";
    nameLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [bottomBar addSubview:nameLabel];

    self.confirmButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.confirmButton.frame = CGRectMake(16, 64, bottomBar.bounds.size.width - 32, 50);
    self.confirmButton.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.confirmButton.backgroundColor = [UIColor systemBlueColor];
    [self.confirmButton setTitle:@"确认此位置" forState:UIControlStateNormal];
    [self.confirmButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.confirmButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    self.confirmButton.layer.cornerRadius = 12;
    [self.confirmButton addTarget:self action:@selector(confirmTapped) forControlEvents:UIControlEventTouchUpInside];
    [bottomBar addSubview:self.confirmButton];

    [self reverseGeocodeCurrentCoord];
}


- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    CGFloat topSafe = 0, bottomSafe = 0;
    if (@available(iOS 11.0, *)) {
        topSafe = self.view.safeAreaInsets.top;
        bottomSafe = self.view.safeAreaInsets.bottom;
    }

    /* 微信不使用标准 UITabBarController，自定义底部导航栏约 49pt。
       若 safeAreaInsets.bottom 不含 tab bar 高度，则手动追加。*/
    if (!self.tabBarController || self.tabBarController.tabBar.hidden) {
        bottomSafe += 49;
    }

    /* 搜索栏 —— 顶部安全距离 */
    CGRect sbFrame = self.searchBar.frame;
    sbFrame.origin.y = topSafe;
    self.searchBar.frame = sbFrame;

    /* 搜索结果列表跟随搜索栏 */
    CGRect rtFrame = self.resultsTable.frame;
    rtFrame.origin.y = CGRectGetMaxY(self.searchBar.frame);
    self.resultsTable.frame = rtFrame;

    /* 底部栏 —— 底部安全距离 */
    if (self.bottomBar) {
        CGRect bbFrame = self.bottomBar.frame;
        bbFrame.origin.y = self.view.bounds.size.height - bbFrame.size.height - bottomSafe;
        self.bottomBar.frame = bbFrame;
    }
}

- (UIImage *)pinImage {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(32, 32), NO, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();

    CGContextSetFillColorWithColor(ctx, [[UIColor systemRedColor] colorWithAlphaComponent:0.9].CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(8, 4, 16, 16));

    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(12, 8, 8, 8));

    CGContextMoveToPoint(ctx, 10, 18);
    CGContextAddLineToPoint(ctx, 16, 28);
    CGContextAddLineToPoint(ctx, 22, 18);
    CGContextClosePath(ctx);
    CGContextSetFillColorWithColor(ctx, [[UIColor systemRedColor] colorWithAlphaComponent:0.9].CGColor);
    CGContextFillPath(ctx);

    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (void)updateCoordLabel {
    self.coordLabel.text = [NSString stringWithFormat:@"%.6f, %.6f",
                            self.currentCoord.latitude, self.currentCoord.longitude];
}

#pragma mark - Map Delegate

- (void)mapView:(MKMapView *)mapView regionDidChangeAnimated:(BOOL)animated {
    CLLocationCoordinate2D center = mapView.centerCoordinate;
    self.currentCoord = center;
    [self updateCoordLabel];
    [self reverseGeocodeCurrentCoord];
}

#pragma mark - Geocoding

- (void)reverseGeocodeCurrentCoord {
    CLLocation *loc = [[CLLocation alloc] initWithLatitude:self.currentCoord.latitude
                                                 longitude:self.currentCoord.longitude];
    CLGeocoder *geocoder = [[CLGeocoder alloc] init];
    __weak typeof(self) weakSelf = self;
    [geocoder reverseGeocodeLocation:loc completionHandler:^(NSArray<CLPlacemark *> *placemarks, NSError *error) {
        if (!placemarks.count || error) return;
        CLPlacemark *pm = placemarks.firstObject;
        NSMutableString *name = [NSMutableString string];
        if (pm.name) [name appendString:pm.name];
        if (pm.locality) [name appendFormat:@"%@%@", name.length ? @" " : @"", pm.locality];
        if (pm.administrativeArea && ![pm.locality isEqualToString:pm.administrativeArea])
            [name appendFormat:@" %@", pm.administrativeArea];
        if (!name.length && pm.country) [name appendString:pm.country];
        if (!name.length) name = [NSMutableString stringWithString:@"未知位置"];

        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.currentName = name;
            UILabel *nl = [weakSelf.view viewWithTag:999];
            nl.text = name;
        });
    }];
}

#pragma mark - Search

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    if (searchText.length < 1) {
        self.searchResults = nil;
        self.resultsTable.hidden = YES;
        return;
    }
    [self performSearch:searchText];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (void)performSearch:(NSString *)query {
    MKLocalSearchRequest *req = [[MKLocalSearchRequest alloc] init];
    req.naturalLanguageQuery = query;
    req.region = self.mapView.region;

    MKLocalSearch *search = [[MKLocalSearch alloc] initWithRequest:req];
    __weak typeof(self) weakSelf = self;
    [search startWithCompletionHandler:^(MKLocalSearchResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            weakSelf.searchResults = response.mapItems;
            weakSelf.resultsTable.hidden = (weakSelf.searchResults.count == 0);
            [weakSelf.resultsTable reloadData];
        });
    }];
}

#pragma mark - Results Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.searchResults.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"c"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"c"];
    }
    MKMapItem *item = self.searchResults[indexPath.row];
    cell.textLabel.text = item.name;
    cell.detailTextLabel.text = item.placemark.title ?: @"";
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    MKMapItem *item = self.searchResults[indexPath.row];
    CLLocationCoordinate2D coord = item.placemark.coordinate;

    self.currentCoord = coord;
    self.currentName = item.name;
    [self updateCoordLabel];

    UILabel *nl = [self.view viewWithTag:999];
    nl.text = item.name;

    MKCoordinateRegion region = MKCoordinateRegionMakeWithDistance(coord, 500, 500);
    [self.mapView setRegion:region animated:YES];

    self.searchResults = nil;
    self.resultsTable.hidden = YES;
    [self.searchBar resignFirstResponder];
    self.searchBar.text = item.name;
}

#pragma mark - Confirm

- (void)confirmTapped {
    // MKMapView 在国内返回 GCJ-02，转换为 WGS-84 再存储
    CLLocationCoordinate2D wgs84 = gcj02ToWgs84(self.currentCoord);
    if (self.onLocationPicked) {
        self.onLocationPicked(wgs84, self.currentName);
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end
