#import "SCIPAddressCell.h"
#import "SensibleTableView.h"

// SCControlCell owns this cache; use the same binding-refresh bookkeeping.
@interface SCControlCell (SCIPAddressBinding)
@property (nonatomic, strong) NSObject *lastLoadedControlValue;
@end

@interface SCIPAddressOctetField : UITextField
@property (nonatomic, strong) UILabel *sc_widthReservation;
@end

@implementation SCIPAddressOctetField

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        // Let UIKit fit the current text, rather than reserve three digits
        // plus padding that leaves gaps beside the dot separators.
        UILabel *reservation = [[UILabel alloc] init];
        reservation.text = @"0";
        reservation.font = self.font ?: [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        reservation.adjustsFontForContentSizeCategory = YES;
        reservation.hidden = YES;
        reservation.translatesAutoresizingMaskIntoConstraints = NO;
        [reservation setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [reservation setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [self addSubview:reservation];

        self.sc_widthReservation = reservation;
        [self addTarget:self action:@selector(sc_updateWidthReservation) forControlEvents:UIControlEventEditingChanged];

        NSLayoutConstraint *width = [self.widthAnchor constraintEqualToAnchor:reservation.widthAnchor];
        width.priority = 999;

        // clang-format off
        [NSLayoutConstraint activateConstraints:@[
            [reservation.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [reservation.topAnchor constraintEqualToAnchor:self.topAnchor],
            width]
        ];
        // clang-format on
    }

    return self;
}

- (void)sc_updateWidthReservation {
    self.sc_widthReservation.text = self.text.length ? self.text : (self.placeholder.length ? self.placeholder : @"0");
}

- (void)setText:(NSString *)text {
    [super setText:text];
    [self sc_updateWidthReservation];
}

- (void)setPlaceholder:(NSString *)placeholder {
    [super setPlaceholder:placeholder];
    [self sc_updateWidthReservation];
}

- (void)setFont:(UIFont *)font {
    [super setFont:font];
    self.sc_widthReservation.font = font;
}

@end

@interface SCIPAddressControl : UIControl
@property (nonatomic, strong) UIStackView *stack;
@end

@implementation SCIPAddressControl

- (CGSize)intrinsicContentSize {
    CGSize size = [self.stack systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
    return CGSizeMake(UIViewNoIntrinsicMetric, size.height);
}

@end

@interface SCIPAddressCell ()
@property (nonatomic, copy, readwrite) NSArray<UITextField *> *octetTextFields;
@property (nonatomic, strong) NSMutableArray<NSString *> *sc_acceptedOctetTexts;
@end

@implementation SCIPAddressCell

+ (instancetype)cellWithText:(NSString *)cellText boundObject:(NSObject *)object ipAddressPropertyName:(NSString *)propertyName {
    return [[self alloc] initWithText:cellText boundObject:object ipAddressPropertyName:propertyName];
}

- (instancetype)initWithText:(NSString *)cellText boundObject:(NSObject *)object ipAddressPropertyName:(NSString *)propertyName {
    return [self initWithText:cellText boundObject:object boundPropertyName:propertyName];
}

- (void)performInitialization {
    [super performInitialization];
    self.selectionStyle = UITableViewCellSelectionStyleNone;

    SCIPAddressControl *control = [[SCIPAddressControl alloc] init];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 0;
    stack.semanticContentAttribute = UISemanticContentAttributeForceLeftToRight;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    control.stack = stack;
    [control addSubview:stack];

    /*
    hermes:
    Let SCControlCell place the full-width container using its ordinary
    title/margin/indentation constraints. Keep the octets at that container's
    leading edge instead of right-aligning an intrinsic-width address.
    */

    // clang-format off
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:control.leadingAnchor],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:control.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:control.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:control.bottomAnchor]
    ]];
    // clang-format on

    NSMutableArray<UITextField *> *fields = [NSMutableArray array];

    for (NSUInteger index = 0; index < 4; index++) {
        if (index > 0) {
            UILabel *dot = [[UILabel alloc] init];
            dot.text = @".";
            dot.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
            dot.textAlignment = NSTextAlignmentCenter;
            dot.adjustsFontForContentSizeCategory = YES;
            dot.textColor = UIColor.secondaryLabelColor;
            dot.isAccessibilityElement = NO;
            [dot setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            [dot setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

            [stack addArrangedSubview:dot];
        }

        UITextField *field = [[SCIPAddressOctetField alloc] init];
        field.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        field.adjustsFontForContentSizeCategory = YES;
        field.textColor = UIColor.secondaryLabelColor;
        field.textAlignment = NSTextAlignmentCenter;
        field.keyboardType = UIKeyboardTypeNumberPad;

        if (@available(iOS 26.0, *)) {
            field.allowsNumberPadPopover = NO;
        }
        else if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) {
            // Older iPads do not expose the popover policy. Use the full
            // numbers/punctuation keyboard; validation still permits digits only.
            field.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        }

        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.spellCheckingType = UITextSpellCheckingTypeNo;
        field.placeholder = @"0";
        field.accessibilityLabel = [NSString localizedStringWithFormat:NSLocalizedString(@"IPv4 octet %lu", nil), (unsigned long)index + 1];
        field.delegate = self;
        [field addTarget:self action:@selector(textFieldEditingChanged:) forControlEvents:UIControlEventEditingChanged];
        [stack addArrangedSubview:field];
        [fields addObject:field];
    }

    self.octetTextFields = fields;
    self.sc_acceptedOctetTexts = [NSMutableArray arrayWithArray:@[@"", @"", @"", @""]];
    self.control = control;
}

- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    [self sc_updateFieldInteraction];
}

- (void)setReadOnly:(BOOL)readOnly {
    _readOnly = readOnly;
    if (readOnly) {
        [self.control endEditing:YES];
    }

    [self sc_updateFieldInteraction];
}

- (void)sc_updateFieldInteraction {
    for (UITextField *field in self.octetTextFields) {
        field.enabled = self.enabled && !self.isReadOnly;
    }
}

- (BOOL)canBecomeFirstResponder {
    return self.enabled && !self.isReadOnly && [super canBecomeFirstResponder];
}

- (BOOL)becomeFirstResponder {
    return self.enabled && !self.isReadOnly && [super becomeFirstResponder];
}

- (BOOL)textFieldShouldBeginEditing:(UITextField *)textField {
    return self.enabled && !self.isReadOnly && [super textFieldShouldBeginEditing:textField];
}

- (NSString *)ipAddress {
    return (NSString *)self.controlValue;
}

- (void)setIpAddress:(NSString *)ipAddress {
    [self sc_displayIPAddress:ipAddress];
    _boundValueLoaded = YES;
    self.lastLoadedControlValue = self.boundValue;
}

- (void)clearControl {
    if (self.isReadOnly) {
        return;
    }

    for (UITextField *field in self.octetTextFields) {
        field.text = @"";
    }

    [self.sc_acceptedOctetTexts setArray:@[@"", @"", @"", @""]];
    [self cellValueChanged];
}

- (NSArray *)inputControlsSortedByTag {
    return self.enabled && !self.isReadOnly ? self.octetTextFields : @[];
}

- (NSObject *)controlValue {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    BOOL allEmpty = YES;

    for (UITextField *field in self.octetTextFields) {
        NSString *text = field.text ?: @"";
        allEmpty = allEmpty && !text.length;

        if (![self sc_isValidOctet:text allowEmpty:YES]) {
            return nil;
        }

        [parts addObject:text.length ? [NSString stringWithFormat:@"%lu", (unsigned long)text.integerValue] : @""];
    }

    if (allEmpty) {
        return @"";
    }

    if ([parts containsObject:@""]) {
        return nil;
    }

    return [parts componentsJoinedByString:@"."];
}

- (BOOL)sc_isValidOctet:(NSString *)text allowEmpty:(BOOL)allowEmpty {
    if (!text.length) {
        return allowEmpty;
    }

    if (text.length > 3) {
        return NO;
    }

    for (NSUInteger index = 0; index < text.length; index++) {
        unichar character = [text characterAtIndex:index];
        if (character < '0' || character > '9') {
            return NO;
        }
    }

    return text.integerValue <= 255;
}

- (BOOL)textField:(UITextField *)textField shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)string {
    if (self.isReadOnly || !self.enabled) {
        return NO;
    }

    NSString *text = textField.text ?: @"";

    if (range.location > text.length || range.length > text.length - range.location) {
        return NO;
    }

    NSString *candidate = [text stringByReplacingCharactersInRange:range withString:string];
    return [self sc_isValidOctet:candidate allowEmpty:YES] && [super textField:textField shouldChangeCharactersInRange:range replacementString:string];
}

- (void)textFieldEditingChanged:(id)sender {
    if (_pauseControlEvents) {
        return;
    }

    NSUInteger index = [self.octetTextFields indexOfObjectIdenticalTo:sender];

    if (index == NSNotFound) {
        return;
    }

    UITextField *field = self.octetTextFields[index];
    NSString *text = field.text ?: @"";
    /*
     UIKit's programmatic insertText: can bypass shouldChangeCharacters.
     Reject its invalid EditingChanged value too, retaining the last accepted
     text instead of letting an out-of-range octet remain in the editor.
     */
    if (self.isReadOnly || !self.enabled || ![self sc_isValidOctet:text allowEmpty:YES]) {
        field.text = self.sc_acceptedOctetTexts[index];
        return;
    }

    self.sc_acceptedOctetTexts[index] = text;
    [super textFieldEditingChanged:sender];
}

- (BOOL)getValueIsValid {
    NSString *value = (NSString *)self.controlValue;
    return value != nil && (!self.valueRequired || value.length > 0);
}

- (void)cellValueChanged {
    if (!self.isReadOnly) {
        [super cellValueChanged];
    }
}

- (void)commitChanges {
    // Keep structural validation even when a caller replaces STV validation.
    if (self.isReadOnly || !self.needsCommit || ![self getValueIsValid] || ![self valueIsValid]) {
        return;
    }

    self.boundValue = self.controlValue;
    [super commitChanges];
}

- (void)loadBoundValueIntoControl {
    if (_boundValueLoaded) {
        return;
    }

    if (!self.boundPropertyName && !self.cellActions.calculatedValue && !self.ownerSection.cellActions.calculatedValue && !self.ownerTableViewModel.cellActions.calculatedValue) {
        return;
    }

    NSObject *value = self.boundValue;
    [self sc_displayIPAddress:value];
    _boundValueLoaded = YES;
    self.lastLoadedControlValue = value;
}

- (void)sc_displayIPAddress:(NSObject *)value {
    NSArray<NSString *> *parts = [value isKindOfClass:NSString.class] ? [(NSString *)value componentsSeparatedByString:@"."] : @[];

    BOOL valid = parts.count == 4;

    for (NSString *part in parts) {
        valid = valid && [self sc_isValidOctet:part allowEmpty:NO];
    }

    // Preserve malformed stored data without displaying a silently truncated
    // or repaired address. It remains invalid until the user corrects it.
    if (!valid) {
        parts = value ? @[[value description]] : @[];
    }

    for (NSUInteger index = 0; index < self.octetTextFields.count; index++) {
        NSString *text = index < parts.count ? parts[index] : @"";
        self.octetTextFields[index].text = text;
        self.sc_acceptedOctetTexts[index] = text;
    }
}

@end
