#pragma once
// The arm64 Objective-C root owns the first word. Clang can fold offsets
// for direct NSObject subclasses into instructions, so this word is part
// of the compiler-visible ABI even with a non-fragile Objective-C runtime.
@class NSString;
_Static_assert(sizeof(Class)==8, "arm64 class word required");
__attribute__((objc_root_class))
@interface NSObject {
@private
    Class isa;
}
+ (id)alloc; + (instancetype)new; + (Class)class; - (instancetype)init;
- (BOOL)isKindOfClass:(Class)c; - (BOOL)isEqual:(id)b;
- (NSString*)description; - (id)copy;
@end
