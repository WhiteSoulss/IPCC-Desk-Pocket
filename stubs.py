"""Small link-time descriptions of public arm64 iOS system interfaces.
They provide symbol names only. No framework binaries are copied into the app.
"""
from pathlib import Path
import json

# Symbol names follow Mach-O convention (C name prefixed with '_').
SYMBOLS = {
    'System': '''
___chkstk_darwin _sscanf _sysctlbyname ___cxa_atexit _bsearch _CCRandomGenerateBytes _pthread_rwlock_init _pthread_rwlock_rdlock _pthread_rwlock_wrlock _pthread_rwlock_unlock _pthread_rwlock_destroy _pthread_once _pthread_getspecific _pthread_key_create _pthread_setspecific _clock_gettime_nsec_np __tlv_bootstrap _sigaction _kqueue _kevent _socketpair _fcntl _pthread_cond_destroy _pthread_mutex_destroy _pthread_cond_timedwait _pthread_cond_signal _pthread_cond_wait _munmap _pthread_attr_destroy _pthread_mutexattr_destroy _opendir _pthread_threadid_np __Unwind_GetIP __Unwind_GetTextRelBase __Unwind_GetDataRelBase _posix_memalign _pthread_mutex_init _pthread_mutexattr_settype _pthread_mutexattr_init _pthread_attr_setstacksize _sysconf _pthread_attr_init _pthread_join _waitpid _pthread_mutex_trylock _dispatch_release _getcwd __tlv_atexit _sched_yield _mmap __dyld_get_image_vmaddr_slide __dyld_get_image_header __dyld_get_image_name __dyld_image_count _strerror_r _pthread_setname_np __Unwind_Backtrace _writev _readdir_r _closedir _dirfd __Unwind_SetIP __Unwind_SetGR __Unwind_GetRegionStart __Unwind_GetIPInfo __Unwind_GetLanguageSpecificData
dyld_stub_binder __NSConcreteGlobalBlock __NSConcreteStackBlock __NSConcreteMallocBlock
__Block_copy __Block_release __Block_object_assign __Block_object_dispose
__dispatch_main_q _dispatch_async _dispatch_sync _dispatch_after _dispatch_time _dispatch_once _dispatch_once_f
_dispatch_get_global_queue _dispatch_queue_create _dispatch_semaphore_create _dispatch_semaphore_wait _dispatch_semaphore_signal
_dispatch_group_create _dispatch_group_enter _dispatch_group_leave _dispatch_group_notify
___stack_chk_fail ___stack_chk_guard ___assert_rtn ___error ___stderrp ___stdoutp
___memcpy_chk ___memset_chk ___strcpy_chk ___strncpy_chk ___strcat_chk ___snprintf_chk ___sprintf_chk
_malloc _calloc _realloc _free _strdup _strndup _memcpy _memcmp _memset _memmove _bzero _bcopy _memchr
_strlen _strcmp _strncmp _strcasecmp _strncasecmp _strcpy _strncpy _strcat _strchr _strrchr _strstr _strtok _strtok_r _strtol _strtoul _strerror _atoi _atol _atof
_snprintf _sprintf _vsnprintf _printf _fprintf _fwrite _fread _fopen _fclose _puts _putchar _fflush _fseek _ftell _rewind _fstat _stat
_abort _exit _open _close _read _write _fsync _unlink _access _lseek _mkdir _rmdir _rename _usleep _sleep _nanosleep _time _gettimeofday _clock_gettime
_round _roundf _ceil _floor _ceilf _floorf _fmin _fmax _sqrt _pow _hypot _fmod _fmodf _fabs _sinf _cosf _sin _cos _log _log2
_getsockname _getpeername _socket _setsockopt _getsockopt _connect _shutdown _inet_pton _inet_ntop _inet_addr _bind _listen _accept _send _recv _sendto _recvfrom _select _poll _getaddrinfo _freeaddrinfo _if_nametoindex _getifaddrs _freeifaddrs
_arc4random _arc4random_uniform _arc4random_buf _getenv _setenv _unsetenv _dlopen _dlsym _dlclose _dlerror
_pthread_create _pthread_self _pthread_detach _pthread_mutex_lock _pthread_mutex_unlock
_CC_SHA256 _CC_SHA1 _CC_MD5 _CC_SHA256_Init _CC_SHA256_Update _CC_SHA256_Final
__Unwind_Resume __Unwind_DeleteException ___udivti3 ___divti3
''',
    'objc': '''
__objc_empty_cache ___objc_personality_v0 _objc_alloc _objc_alloc_init _objc_allocWithZone _objc_opt_new _objc_opt_self _objc_opt_class _objc_opt_isKindOfClass _objc_opt_respondsToSelector
_objc_msgSend _objc_msgSendSuper _objc_msgSendSuper2 _objc_msgLookup _objc_getClass _objc_getMetaClass _objc_getProtocol _objc_lookUpClass _objc_getClassList _objc_copyClassList
_objc_release _objc_retain _objc_retainBlock _objc_retainAutoreleasedReturnValue _objc_retainAutorelease _objc_retainAutoreleaseReturnValue _objc_unsafeClaimAutoreleasedReturnValue
_objc_autorelease _objc_autoreleasePoolPush _objc_autoreleasePoolPop _objc_autoreleaseReturnValue _objc_storeStrong _objc_storeWeak _objc_initWeak _objc_destroyWeak _objc_loadWeakRetained _objc_loadWeak _objc_copyWeak _objc_moveWeak
_objc_setProperty _objc_getProperty _objc_setProperty_atomic _objc_setProperty_nonatomic _objc_setProperty_atomic_copy _objc_setProperty_nonatomic_copy _objc_copyStruct
_objc_sync_enter _objc_sync_exit _objc_begin_catch _objc_end_catch _objc_exception_throw _objc_exception_rethrow _objc_enumerationMutation _objc_setAssociatedObject _objc_getAssociatedObject
_objc_registerClassPair _objc_allocateClassPair _class_addMethod _object_getClass _sel_registerName _sel_getName _class_getName _class_getSuperclass
''',
    'CoreFoundation': '''
___CFConstantStringClassReference _CFRelease _CFRetain _CFGetTypeID _CFStringGetTypeID _CFDataGetTypeID _CFDataGetBytePtr _CFDataGetLength _CFStringGetCString _CFStringGetLength _CFStringCreateWithCString _kCFAllocatorDefault _kCFBooleanTrue _kCFBooleanFalse
_CFPropertyListCreateData _CFPropertyListCreateWithData _CFRunLoopGetMain _CFRunLoopGetCurrent _CFRunLoopRun _CFRunLoopStop
''',
    'Foundation': '''
_NSLog _NSClassFromString _NSStringFromClass _NSStringFromSelector _NSSelectorFromString _NSHomeDirectory _NSTemporaryDirectory _NSSearchPathForDirectoriesInDomains _NSLocalizedDescriptionKey _NSUnderlyingErrorKey _NSDefaultRunLoopMode _NSRunLoopCommonModes _NSFontAttributeName _NSForegroundColorAttributeName
_NSFileSize _NSFilePosixPermissions _NSFileModificationDate _NSURLFileSizeKey _NSURLIsRegularFileKey _NSURLErrorDomain _NSCocoaErrorDomain _NSPOSIXErrorDomain _NSInvalidArgumentException
_NSExtensionItemAttachmentsKey _NSURLErrorFailingURLStringErrorKey
''',
    'UIKit': '''
_UIApplicationMain _UIFontWeightRegular _UIFontWeightMedium _UIFontWeightSemibold _UIFontWeightBold _UIFontWeightHeavy _UIFontWeightLight _UIFontWeightThin _UIFontWeightBlack
_UIFontTextStyleBody _UIFontTextStyleTitle1 _UIFontTextStyleTitle2 _UIFontTextStyleTitle3 _UIFontTextStyleLargeTitle _UIFontTextStyleHeadline _UIFontTextStyleSubheadline _UIFontTextStyleCaption1 _UIFontTextStyleCaption2 _UIFontTextStyleFootnote _UIFontTextStyleCallout
_UIApplicationOpenSettingsURLString _UIApplicationDidBecomeActiveNotification _UIApplicationDidEnterBackgroundNotification _UIApplicationWillEnterForegroundNotification
_UIApplicationLaunchOptionsURLKey _UIBackgroundTaskInvalid _UIEdgeInsetsZero _UIKeyboardWillShowNotification _UIKeyboardWillHideNotification _UIImagePNGRepresentation _UIImageJPEGRepresentation
''',
    'CoreLocation': '''
_kCLLocationAccuracyBest _kCLLocationAccuracyNearestTenMeters _kCLLocationAccuracyHundredMeters _kCLLocationAccuracyKilometer _kCLLocationAccuracyThreeKilometers _kCLLocationAccuracyReduced
_kCLErrorDomain _kCLDistanceFilterNone _CLLocationCoordinate2DIsValid _CLLocationCoordinate2DMake
''',
    'CoreGraphics': '''
_CGRectZero _CGPointZero _CGSizeZero _CGAffineTransformIdentity _CGRectGetWidth _CGRectGetHeight _CGRectGetMinX _CGRectGetMaxX _CGRectGetMinY _CGRectGetMaxY _CGRectGetMidX _CGRectGetMidY _CGRectInset _CGRectOffset _CGRectContainsPoint _CGRectIsEmpty _CGRectIntegral
''',
    'QuartzCore': '_CACurrentMediaTime _kCAGravityResizeAspect _kCACornerCurveContinuous',
    'UniformTypeIdentifiers': '_UTTypeData _UTTypeContent _UTTypeItem _UTTypeFileURL _UTTypeZIP _UTTypeArchive _UTTypeJSON _UTTypeXML _UTTypePropertyList _UTTypePlainText',
    'CoreTelephony': '_CTRadioAccessTechnologyNR _CTRadioAccessTechnologyNRNSA _CTRadioAccessTechnologyLTE _CTServiceRadioAccessTechnologyDidChangeNotification',
    'Security': '_SecRandomCopyBytes _kSecRandomDefault _SecItemAdd _SecItemDelete _SecItemCopyMatching _SecItemUpdate',
    'z':'_inflate _inflateInit_ _inflateInit2_ _inflateEnd _crc32 _uncompress _compress _compress2 _deflateInit2_ _deflate _deflateEnd _zlibVersion',
}
CLASSES = {
    'objc': 'NSObject Protocol',
    'Foundation': '''
NSString NSMutableString NSAttributedString NSMutableAttributedString NSArray NSMutableArray NSDictionary NSMutableDictionary NSSet NSMutableSet NSEnumerator NSNull NSValue NSNumber NSDecimalNumber
NSPredicate NSRegularExpression NSTextCheckingResult NSCharacterSet NSMutableCharacterSet NSScanner NSFormatter NSNumberFormatter NSLocale NSBundle NSProcessInfo NSUserDefaults NSFileManager NSFileHandle NSDirectoryEnumerator NSFileCoordinator
NSData NSMutableData NSUUID NSDate NSDateFormatter NSISO8601DateFormatter NSCalendar NSCalendarDate NSRunLoop NSTimer NSTimeZone NSIndexPath NSIndexSet NSMutableIndexSet
NSNotification NSNotificationCenter NSOperation NSOperationQueue NSBlockOperation NSLock NSRecursiveLock NSThread NSProgress NSCache
NSError NSException NSJSONSerialization NSPropertyListSerialization NSKeyedArchiver NSKeyedUnarchiver NSInputStream NSOutputStream NSStream NSInvocation NSMethodSignature
NSURL NSURLComponents NSURLQueryItem NSURLRequest NSMutableURLRequest NSURLResponse NSHTTPURLResponse NSURLSession NSURLSessionDataTask NSURLSessionConfiguration NSURLSessionTask NSURLSessionDownloadTask NSURLCache
NSByteCountFormatter NSFileWrapper NSItemProvider NSPipe NSCountedSet NSMapTable NSOrderedSet NSMutableOrderedSet NSMeasurement NSDecimalNumberHandler
''',
    'UIKit': '''
UIResponder UIApplication UIWindow UIScreen UIScene UIWindowScene UISceneConfiguration UISceneSession UIView UIViewController UILabel UIButton UITextField UITextView UIScrollView UIStackView UITableView UITableViewCell UITableViewController UITableViewHeaderFooterView UICollectionView UICollectionViewCell UICollectionViewController
UIColor UIImage UIImageView UIImageSymbolConfiguration UIFont UIFontMetrics UIFontDescriptor UIBezierPath UIVisualEffectView UIBlurEffect UIProgressView UIActivityIndicatorView UIActivityViewController UIControl UISwitch UISlider UISegmentedControl UISearchBar
UINavigationController UINavigationItem UINavigationBar UINavigationBarAppearance UITabBarController UITabBar UITabBarItem UIToolbar UIBarButtonItem UIBarButtonItemGroup UIAction UIMenu UIButtonConfiguration UIListContentConfiguration
UIAlertController UIAlertAction UIPopoverPresentationController UIPasteboard UIDevice UIDocumentPickerViewController UIDocument UIDocumentInteractionController UIPickerView
NSLayoutConstraint NSLayoutAnchor NSLayoutDimension NSLayoutXAxisAnchor NSLayoutYAxisAnchor UILayoutGuide UIGestureRecognizer UITapGestureRecognizer UILongPressGestureRecognizer
UIImpactFeedbackGenerator UINotificationFeedbackGenerator UIVibrancyEffect UISelectionFeedbackGenerator UITraitCollection UIContextMenuConfiguration
''',
    'CoreLocation': 'CLLocationManager CLLocation CLPlacemark CLGeocoder CLRegion CLCircularRegion CLVisit',
    'CoreTelephony': 'CTTelephonyNetworkInfo CTCarrier CTCellularData',
    'QuartzCore': 'CALayer CAShapeLayer CAGradientLayer CATransaction CABasicAnimation',
    'UniformTypeIdentifiers':'UTType',
    'SafariServices':'SFSafariViewController',
    'WebKit':'WKWebView WKWebViewConfiguration WKUserContentController WKUserScript WKNavigation',
    'QuickLook':'QLPreviewController',
}
DYLIBS = {'System':'/usr/lib/libSystem.B.dylib','objc':'/usr/lib/libobjc.A.dylib','z':'/usr/lib/libz.1.dylib'}

def generate(directory):
    directory=Path(directory)
    directory.mkdir(exist_ok=True,parents=True)
    paths=[]
    for key in dict.fromkeys(list(SYMBOLS)+list(CLASSES)):
        symbols=SYMBOLS.get(key,'').split()
        for cls in CLASSES.get(key,'').split():
            symbols.extend(['_OBJC_CLASS_$_'+cls, '_OBJC_METACLASS_$_'+cls])
        install=DYLIBS.get(key, f'/System/Library/Frameworks/{key}.framework/{key}')
        path=directory/(key+'.tbd')
        tbd='''--- !tapi-tbd
tbd-version: 4
targets: [ arm64-ios ]
install-name: '%s'
current-version: 1.0
compatibility-version: 1.0
exports:
  - targets: [ arm64-ios ]
    symbols: %s
...
''' % (install,json.dumps(symbols))
        path.write_text(tbd)
        paths.append(str(path))
    return paths

if __name__=="__main__":
    import sys
    generate(sys.argv[1])

def framework_for(sym):
    """Only infer familiar Apple framework names. Never guess an unknown C symbol."""
    import re
    cls=re.fullmatch(r'_OBJC_(?:META)?CLASS_\$_([A-Za-z0-9_]+)',sym)
    if cls:
        name=cls[1]
        for framework, names in CLASSES.items():
            if name in names.split():
                return framework
        for prefix,framework in (
            ('UI','UIKit'),('NSLayout','UIKit'),('NS','Foundation'),('CL','CoreLocation'),
            ('CTTelephony','CoreTelephony'),('CA','QuartzCore'),('WK','WebKit'),
            ('UT','UniformTypeIdentifiers'),('QL','QuickLook')):
            if name.startswith(prefix):
                return framework
        return None
    for prefix,framework in (
        ('_objc_','objc'),('_dispatch_','System'),('_pthread_','System'),('_CC_','System'),
        ('_UI','UIKit'),('_NS','Foundation'),('_CG','CoreGraphics'),('_CL','CoreLocation'),
        ('_kCL','CoreLocation'),('_CF','CoreFoundation'),('_kCF','CoreFoundation'),
        ('_Sec','Security'),('_kSec','Security'),('_UTType','UniformTypeIdentifiers'),
        ('_CTRadio','CoreTelephony'),('_CTService','CoreTelephony'),('_kCA','QuartzCore')
    ):
        if sym.startswith(prefix):
            return framework
    return None

def add_symbol(key, sym):
    import re
    if key not in DYLIBS and not re.fullmatch(r'[A-Za-z][A-Za-z0-9_]+',key):
        raise ValueError('Invalid framework name')
    if not re.fullmatch(r'[_A-Za-z][A-Za-z0-9_$]*',sym):
        raise ValueError('Invalid link symbol')
    if sym not in SYMBOLS.get(key,'').split():
        SYMBOLS[key]=SYMBOLS.get(key,'')+' '+sym
