#import "SCTableViewCell.h"

NS_ASSUME_NONNULL_BEGIN

/// Edits an IPv4 address as four numeric text fields separated by three dots.
/// Bind to an NSString property, Core Data String attribute, dictionary entry,
/// or user-defaults key.
/// The bound value is a string; boundObject is the owner of that property/key.
/// Each octet accepts one to three ASCII digits with a value from 0 through 255.
/// Valid complete edits commit without leading zeroes. Partial or invalid input
/// never overwrites a saved value, even when custom validation returns YES.
/// All-empty input stores an empty string unless valueRequired is YES.
/// Live/deferred commits and rollback follow the standard STV binding policy.
/// Malformed stored data appears in the first field for correction, not repair.
/// This editor supports IPv4 only; it does not accept hostnames or IPv6.
@interface SCIPAddressCell : SCControlCell

/// Creates an IPv4 editor bound to a string value.
/// - Parameter cellText: The title displayed beside the address.
/// - Parameter object: The object owning the string property or defaults key.
/// - Parameter propertyName: The name of the string property or defaults key.
+ (instancetype)cellWithText:(nullable NSString *)cellText boundObject:(nullable NSObject *)object ipAddressPropertyName:(nullable NSString *)propertyName;

/// Initializes an IPv4 editor bound to a string value.
/// - Parameter cellText: The title displayed beside the address.
/// - Parameter object: The object owning the string property or defaults key.
/// - Parameter propertyName: The name of the string property or defaults key.
- (instancetype)initWithText:(nullable NSString *)cellText boundObject:(nullable NSObject *)object ipAddressPropertyName:(nullable NSString *)propertyName;

/// Whether the address is display-only. Default: NO. Read-only cells cannot
/// focus, edit, clear, or commit changes. This is independent of cell.enabled.
@property (nonatomic, getter=isReadOnly) BOOL readOnly;

/// The displayed IPv4 address. Assigning updates the four fields without
/// writing to a bound object or sending value-change actions. Useful for an
/// unbound read-only cell; explicit binding reloads still use the bound value.
/// The getter returns canonical decimal text, an empty string for empty input,
/// or nil for a partial/invalid address. Setting nil clears the display.
@property (nonatomic, copy, nullable) NSString *ipAddress;

/// The four editable octets in network order. Customize appearance, but retain
/// the installed delegates and editing targets to preserve validation/binding.
@property (nonatomic, copy, readonly) NSArray<UITextField *> *octetTextFields;

@end

NS_ASSUME_NONNULL_END
