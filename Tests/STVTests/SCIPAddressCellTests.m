@import XCTest;
@import STV;

@interface STVIPAddressObject : NSObject
@property (nonatomic, copy) NSString *address;
@end
@implementation STVIPAddressObject
@end

@interface STVReadOnlyIPAddressObject : NSObject
@property (nonatomic, readonly) NSString *address;
@end
@implementation STVReadOnlyIPAddressObject
- (NSString *)address {
    return @"10.0.0.1";
}
@end

@interface SCIPAddressCellTests : XCTestCase
@end

@implementation SCIPAddressCellTests

- (void)testStringBindingLoadsFourEditableOctets {
    Class cellClass = NSClassFromString(@"SCIPAddressCell");
    XCTAssertNotNil(cellClass, @"STV must export its IPv4 editor");
    if (!cellClass) {
        return;
    }

    NSMutableDictionary *object = [@{@"address": @"192.168.80.12"} mutableCopy];
    SCControlCell *cell = [cellClass cellWithText:@"IP Address" boundObject:object boundPropertyName:@"address"];
    [cell reloadBoundValue];
    NSArray<UITextField *> *fields = [cell valueForKey:@"octetTextFields"];
    XCTAssertEqual(fields.count, 4u);
    XCTAssertEqualObjects([fields valueForKey:@"text"], (@[@"192", @"168", @"80", @"12"]));
    XCTAssertEqualObjects(cell.controlValue, @"192.168.80.12");
    XCTAssertTrue([cell valueIsValid]);
    for (UITextField *field in fields) {
        UIKeyboardType expected = UIKeyboardTypeNumberPad;
        if (@available(iOS 26.0, *)) {
            XCTAssertFalse(field.allowsNumberPadPopover);
        }
        else if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) {
            expected = UIKeyboardTypeNumbersAndPunctuation;
        }

        XCTAssertEqual(field.keyboardType, expected);
        XCTAssertEqual(field.delegate, cell);
        XCTAssertTrue(field.enabled);
    }
}

- (SCControlCell *)editorForObject:(NSObject *)object {
    SCControlCell *cell = [NSClassFromString(@"SCIPAddressCell") cellWithText:@"IP Address" boundObject:object boundPropertyName:@"address"];
    [cell reloadBoundValue];
    return cell;
}

- (void)testOctetInputRejectsNonDecimalAndOutOfRangeReplacements {
    SCControlCell *cell = [self editorForObject:[@{@"address": @"192.168.80.12"} mutableCopy]];
    UITextField *field = [[cell valueForKey:@"octetTextFields"] firstObject];
    for (NSString *invalid in @[@"256", @"999", @"1000", @"-1", @"+1", @"1.2", @" 1", @"1 ", @"abc", @"１２", @"١٢", @"1\n"]) {
        XCTAssertFalse([field.delegate textField:field shouldChangeCharactersInRange:NSMakeRange(0, field.text.length) replacementString:invalid], @"%@", invalid);
    }
    for (NSString *valid in @[@"0", @"1", @"255", @"001", @""]) {
        XCTAssertTrue([field.delegate textField:field shouldChangeCharactersInRange:NSMakeRange(0, field.text.length) replacementString:valid], @"%@", valid);
    }
    field.text = @"25";
    XCTAssertFalse([field.delegate textField:field shouldChangeCharactersInRange:NSMakeRange(2, 0) replacementString:@"6"]);
    XCTAssertTrue([field.delegate textField:field shouldChangeCharactersInRange:NSMakeRange(2, 0) replacementString:@"5"]);
    __block BOOL callbackRan = NO;
    cell.cellActions.shouldChangeCharactersInRange = ^BOOL(SCTableViewCell *c, NSIndexPath *p, UITextField *f, NSRange r, NSString *s) {
        callbackRan = YES;
        return NO;
    };
    XCTAssertFalse([field.delegate textField:field shouldChangeCharactersInRange:NSMakeRange(0, 2) replacementString:@"12"]);
    XCTAssertTrue(callbackRan);
}

- (void)testValidEditsCommitCanonicalStringAndPartialEditsPreserveSavedValue {
    NSMutableDictionary *object = [@{@"address": @"192.168.80.12"} mutableCopy];
    SCControlCell *cell = [self editorForObject:object];
    NSArray<UITextField *> *fields = [cell valueForKey:@"octetTextFields"];
    fields[0].text = @"000";
    fields[1].text = @"255";
    fields[2].text = @"080";
    [cell cellValueChanged];
    XCTAssertEqualObjects(object[@"address"], @"0.255.80.12");
    fields[3].text = @"";
    [cell cellValueChanged];
    XCTAssertFalse([cell valueIsValid]);
    XCTAssertNil(cell.controlValue);
    XCTAssertTrue(cell.needsCommit);
    XCTAssertEqualObjects(object[@"address"], @"0.255.80.12");
    cell.autoValidateValue = NO;
    cell.cellActions.valueIsValid = ^BOOL(SCTableViewCell *c, NSIndexPath *p) { return YES; };
    fields[3].text = @"256";
    [cell cellValueChanged];
    XCTAssertEqualObjects(object[@"address"], @"0.255.80.12", @"Custom validation cannot permit malformed IPv4 storage");
}

- (void)testEmptyIsOptionalButPartialOrMalformedInputIsNot {
    SCControlCell *cell = [self editorForObject:[NSMutableDictionary dictionary]];
    XCTAssertTrue([cell valueIsValid]);
    XCTAssertEqualObjects(cell.controlValue, @"");
    cell.valueRequired = YES;
    XCTAssertFalse([cell valueIsValid]);
    cell.valueRequired = NO;
    for (id invalid in @[@"1.2.3", @"1.2.3.4.5", @"1.2.3.256", @"1.2.x.4", @"...", @42]) {
        cell.boundObject = [@{@"address": invalid} mutableCopy];
        [cell reloadBoundValue];
        XCTAssertFalse([cell valueIsValid], @"%@", invalid);
        [cell cellValueChanged];
        XCTAssertEqualObjects([(NSDictionary *)cell.boundObject objectForKey:@"address"], invalid);
    }
}

- (void)testPropertyTypeGeneratesDefaultsBackedEditorAndReopensCommittedString {
    NSString *key = [@"STVIPAddress" stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    @try {
        [defaults setObject:@"192.168.80.12" forKey:key];
        SCUserDefaultsDefinition *definition = [SCUserDefaultsDefinition definitionWithUserDefaultsKeyNames:@[key] keyTitles:@[@"IP Address"]];
        SCPropertyDefinition *property = [definition propertyDefinitionWithName:key];
        // The new enum value must not renumber existing property types.
        property.type = SCPropertyTypeIPAddress;
        XCTAssertEqual(SCPropertyTypeIPAddress, 170);
        XCTAssertEqual(SCPropertyTypeNone, 160);
        SCTableViewModel *model = [[SCTableViewModel alloc] init];
        [model generateSectionsForUserDefaultsDefinition:definition];
        SCControlCell *cell = (SCControlCell *)[model cellWithBoundPropertyName:key];
        XCTAssertTrue([cell isKindOfClass:NSClassFromString(@"SCIPAddressCell")]);
        if (!cell) {
            return;
        }

        [cell reloadBoundValue];
        NSArray<UITextField *> *fields = [cell valueForKey:@"octetTextFields"];
        fields[3].text = @"255";
        [cell cellValueChanged];
        XCTAssertEqualObjects([defaults stringForKey:key], @"192.168.80.255");
        SCTableViewModel *reopenedModel = [[SCTableViewModel alloc] init];
        [reopenedModel generateSectionsForUserDefaultsDefinition:definition];
        SCControlCell *reopened = (SCControlCell *)[reopenedModel cellWithBoundPropertyName:key];
        [reopened reloadBoundValue];
        XCTAssertEqualObjects(reopened.controlValue, @"192.168.80.255");
    }
    @finally {
        [defaults removeObjectForKey:key];
    }
}

- (void)testDeferredEditsCommitAndLiveEditsRollBack {
    NSMutableDictionary *object = [@{@"address": @"192.168.80.12"} mutableCopy];
    SCIPAddressCell *cell = [SCIPAddressCell cellWithText:@"IP Address" boundObject:object ipAddressPropertyName:@"address"];
    [cell reloadBoundValue];
    cell.commitChangesLive = NO;
    cell.octetTextFields[3].text = @"0";
    [cell cellValueChanged];
    XCTAssertEqualObjects(object[@"address"], @"192.168.80.12");
    [cell commitChanges];
    XCTAssertEqualObjects(object[@"address"], @"192.168.80.0");
    [cell rollbackToInitialBoundValue];
    [cell reloadBoundValue];
    XCTAssertEqualObjects(cell.controlValue, @"192.168.80.12");
}

- (void)testGeneratedObjectPropertyAndImmutableStringItemBindings {
    STVIPAddressObject *object = [[STVIPAddressObject alloc] init];
    object.address = @"192.168.80.12";
    SCClassDefinition *definition = [SCClassDefinition definitionWithClass:STVIPAddressObject.class propertyNamesString:@"address"];
    [definition propertyDefinitionWithName:@"address"].type = SCPropertyTypeIPAddress;
    SCObjectSection *section = [SCObjectSection sectionWithHeaderTitle:nil boundObject:object boundObjectDefinition:definition];
    SCIPAddressCell *cell = (SCIPAddressCell *)[section cellForPropertyName:@"address"];
    XCTAssertTrue([cell isKindOfClass:SCIPAddressCell.class]);
    [cell reloadBoundValue];
    cell.octetTextFields[0].text = @"0";
    [cell cellValueChanged];
    XCTAssertEqualObjects(object.address, @"0.168.80.12");

    NSMutableArray *strings = [@[@"192.168.80.12"] mutableCopy];
    SCStringDefinition *stringDefinition = [SCStringDefinition definition];
    stringDefinition.stringPropertyDefinition.type = SCPropertyTypeIPAddress;
    SCArrayStore *store = [SCArrayStore storeWithObjectsArray:strings defaultDefiniton:stringDefinition];
    SCObjectSection *stringSection = [SCObjectSection sectionWithHeaderTitle:nil boundObject:strings.firstObject boundObjectStore:store propertyGroup:nil];
    SCIPAddressCell *stringCell = (SCIPAddressCell *)[stringSection cellAtIndex:0];
    XCTAssertTrue([stringCell isKindOfClass:SCIPAddressCell.class]);
    [stringCell reloadBoundValue];
    stringCell.octetTextFields[3].text = @"255";
    [stringCell cellValueChanged];
    XCTAssertEqualObjects(strings.firstObject, @"192.168.80.255");
    XCTAssertEqualObjects(stringCell.boundObject, @"192.168.80.255");
}

- (void)testCoreDataStringAttributeSavesToSQLiteAndReloadsInFreshContext {
    NSAttributeDescription *attribute = [[NSAttributeDescription alloc] init];
    attribute.name = @"address";
    attribute.attributeType = NSStringAttributeType;
    attribute.optional = YES;
    NSEntityDescription *entity = [[NSEntityDescription alloc] init];
    entity.name = @"NetworkDevice";
    entity.managedObjectClassName = @"NSManagedObject";
    entity.properties = @[attribute];
    NSManagedObjectModel *schema = [[NSManagedObjectModel alloc] init];
    schema.entities = @[entity];
    NSURL *directory = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSError *error = nil;
    XCTAssertTrue([NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:&error]);
    XCTAssertNil(error);
    NSURL *url = [directory URLByAppendingPathComponent:@"IPv4.sqlite"];
    NSPersistentStoreCoordinator *coordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:schema];
    NSPersistentStoreCoordinator *readerCoordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:schema];
    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    NSManagedObjectContext *reader = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    @try {
        XCTAssertNotNil([coordinator addPersistentStoreWithType:NSSQLiteStoreType configuration:nil URL:url options:nil error:&error]);
        XCTAssertNil(error);
        context.persistentStoreCoordinator = coordinator;
        NSManagedObject *device = [NSEntityDescription insertNewObjectForEntityForName:@"NetworkDevice" inManagedObjectContext:context];
        [device setValue:@"192.168.80.12" forKey:@"address"];
        XCTAssertTrue([context save:&error]);
        XCTAssertNil(error);
        SCEntityDefinition *definition = [SCEntityDefinition definitionWithEntityName:@"NetworkDevice" managedObjectContext:context propertyNamesString:@"address"];
        [definition propertyDefinitionWithName:@"address"].type = SCPropertyTypeIPAddress;
        SCTableViewModel *model = [[SCTableViewModel alloc] init];
        [model generateSectionsForObject:device withDefinition:definition];
        SCIPAddressCell *cell = (SCIPAddressCell *)[model cellWithBoundPropertyName:@"address"];
        XCTAssertTrue([cell isKindOfClass:SCIPAddressCell.class]);
        XCTAssertTrue([cell.boundObjectStore isKindOfClass:SCCoreDataStore.class]);
        if (!cell) {
            return;
        }

        [cell reloadBoundValue];
        XCTAssertEqualObjects(cell.controlValue, @"192.168.80.12");
        cell.octetTextFields[3].text = @"255";
        [cell textFieldEditingChanged:cell.octetTextFields[3]];
        XCTAssertEqualObjects([device valueForKey:@"address"], @"192.168.80.255");
        SCCoreDataStore *store = (SCCoreDataStore *)cell.boundObjectStore;
        XCTAssertTrue([store commitDataWithError:&error]);
        XCTAssertNil(error);
        cell.octetTextFields[2].text = @"";
        [cell textFieldEditingChanged:cell.octetTextFields[2]];
        XCTAssertFalse([cell valueIsValid]);
        [cell commitChanges];
        XCTAssertEqualObjects([device valueForKey:@"address"], @"192.168.80.255");
        XCTAssertTrue([store commitDataWithError:&error]);
        XCTAssertNil(error);

        XCTAssertNotNil([readerCoordinator addPersistentStoreWithType:NSSQLiteStoreType configuration:nil URL:url options:nil error:&error]);
        XCTAssertNil(error);
        reader.persistentStoreCoordinator = readerCoordinator;
        NSArray<NSManagedObject *> *saved = [reader executeFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"NetworkDevice"] error:&error];
        XCTAssertNil(error);
        XCTAssertEqual(saved.count, 1u);
        XCTAssertEqualObjects([saved.firstObject valueForKey:@"address"], @"192.168.80.255");
        SCEntityDefinition *readerDefinition = [SCEntityDefinition definitionWithEntityName:@"NetworkDevice" managedObjectContext:reader propertyNamesString:@"address"];
        [readerDefinition propertyDefinitionWithName:@"address"].type = SCPropertyTypeIPAddress;
        SCObjectSection *reopenedSection = [SCObjectSection sectionWithHeaderTitle:nil boundObject:saved.firstObject boundObjectDefinition:readerDefinition];
        SCIPAddressCell *reopenedCell = (SCIPAddressCell *)[reopenedSection cellForPropertyName:@"address"];
        [reopenedCell reloadBoundValue];
        XCTAssertEqualObjects(reopenedCell.controlValue, @"192.168.80.255");
    }
    @finally {
        [reader reset];
        [context reset];
        for (NSPersistentStoreCoordinator *owner in @[readerCoordinator, coordinator]) {
            for (NSPersistentStore *persistentStore in owner.persistentStores) {
                XCTAssertTrue([owner removePersistentStore:persistentStore error:&error]);
            }
        }

        XCTAssertTrue([coordinator destroyPersistentStoreAtURL:url withType:NSSQLiteStoreType options:nil error:&error]);
        XCTAssertTrue([NSFileManager.defaultManager removeItemAtURL:directory error:&error]);
    }
}

- (void)testEditingChangedRejectsInputThatBypassesTheTextFieldDelegate {
    NSMutableDictionary *object = [@{@"address": @"192.168.80.12"} mutableCopy];
    SCIPAddressCell *cell = (SCIPAddressCell *)[self editorForObject:object];
    UITextField *field = cell.octetTextFields.firstObject;
    field.text = @"256";
    [cell textFieldEditingChanged:field];
    XCTAssertEqualObjects(field.text, @"192");
    XCTAssertEqualObjects(object[@"address"], @"192.168.80.12");
    field.text = @"255";
    [cell textFieldEditingChanged:field];
    XCTAssertEqualObjects(object[@"address"], @"255.168.80.12");
    field.text = @"999";
    [cell textFieldEditingChanged:field];
    XCTAssertEqualObjects(field.text, @"255");
}

- (void)testEnabledStateAndClearApplyToEveryOctet {
    NSMutableDictionary *object = [@{@"address": @"192.168.80.12"} mutableCopy];
    SCIPAddressCell *cell = (SCIPAddressCell *)[self editorForObject:object];
    cell.enabled = NO;
    for (UITextField *field in cell.octetTextFields) {
        XCTAssertFalse(field.enabled);
    }

    cell.enabled = YES;
    for (UITextField *field in cell.octetTextFields) {
        XCTAssertTrue(field.enabled);
    }

    [cell clearControl];
    XCTAssertEqualObjects(cell.controlValue, @"");
    XCTAssertEqualObjects(object[@"address"], @"");
    XCTAssertEqualObjects([cell.octetTextFields valueForKey:@"text"], (@[@"", @"", @"", @""]));
}

- (void)testReadOnlyAddressDisplaysStandaloneStringWithoutEditingOrCommitting {
    SCIPAddressCell *cell = [SCIPAddressCell cellWithText:@"IP Address"];
    BOOL supportsReadOnly = [cell respondsToSelector:NSSelectorFromString(@"setReadOnly:")];
    XCTAssertTrue(supportsReadOnly, @"The IP cell must provide a read-only mode");
    if (!supportsReadOnly) {
        return;
    }

    [cell setValue:@YES forKey:@"readOnly"];
    [cell setValue:@"192.168.80.12" forKey:@"ipAddress"];
    XCTAssertEqualObjects([cell.octetTextFields valueForKey:@"text"], (@[@"192", @"168", @"80", @"12"]));
    XCTAssertEqualObjects([cell valueForKey:@"ipAddress"], @"192.168.80.12");
    [cell reloadBoundValue];
    XCTAssertEqualObjects(cell.controlValue, @"192.168.80.12");
    XCTAssertFalse(cell.canBecomeFirstResponder);
    XCTAssertFalse([cell becomeFirstResponder]);
    XCTAssertEqual(cell.inputControlsSortedByTag.count, 0u);
    for (UITextField *field in cell.octetTextFields) {
        XCTAssertFalse(field.enabled);
        XCTAssertFalse([cell textFieldShouldBeginEditing:field]);
    }

    [cell clearControl];
    XCTAssertEqualObjects(cell.controlValue, @"192.168.80.12");
    XCTAssertFalse(cell.needsCommit);
    [cell setValue:@"10.0.0.255" forKey:@"ipAddress"];
    XCTAssertEqualObjects(cell.controlValue, @"10.0.0.255");
    XCTAssertFalse(cell.needsCommit);
    [cell setValue:@NO forKey:@"readOnly"];
    XCTAssertTrue(cell.canBecomeFirstResponder);
    for (UITextField *field in cell.octetTextFields) {
        XCTAssertTrue(field.enabled);
    }
}

- (void)testGeneratedReadOnlyStringPropertyUsesDisplayOnlyAddressCell {
    STVReadOnlyIPAddressObject *object = [[STVReadOnlyIPAddressObject alloc] init];
    SCClassDefinition *definition = [SCClassDefinition definitionWithClass:object.class propertyNamesString:@"address"];
    SCPropertyDefinition *property = [definition propertyDefinitionWithName:@"address"];
    property.type = SCPropertyTypeIPAddress;
    XCTAssertTrue(property.dataReadOnly);
    SCObjectSection *section = [SCObjectSection sectionWithHeaderTitle:nil boundObject:object boundObjectDefinition:definition];
    SCIPAddressCell *cell = (SCIPAddressCell *)[section cellForPropertyName:@"address"];
    XCTAssertNotNil(cell);
    [cell reloadBoundValue];
    XCTAssertTrue(cell.isReadOnly);
    XCTAssertEqualObjects(cell.ipAddress, @"10.0.0.1");
    XCTAssertFalse(cell.canBecomeFirstResponder);
}

- (void)testReadOnlyBoundAddressDoesNotWriteOrDispatchChanges {
    NSMutableDictionary *object = [@{@"address": @"192.168.80.12"} mutableCopy];
    SCIPAddressCell *cell = (SCIPAddressCell *)[self editorForObject:object];
    XCTAssertFalse(cell.isReadOnly);
    cell.readOnly = YES;
    cell.ipAddress = @"10.0.0.255";
    XCTAssertEqualObjects(object[@"address"], @"192.168.80.12");
    [cell reloadBoundValue];
    XCTAssertEqualObjects(cell.ipAddress, @"192.168.80.12");
    cell.octetTextFields[0].text = @"255";
    [cell textFieldEditingChanged:cell.octetTextFields[0]];
    XCTAssertEqualObjects(cell.ipAddress, @"192.168.80.12");
    [cell cellValueChanged];
    [cell commitChanges];
    XCTAssertFalse(cell.needsCommit);
    XCTAssertEqualObjects(object[@"address"], @"192.168.80.12");
    cell.enabled = NO;
    cell.readOnly = NO;
    for (UITextField *field in cell.octetTextFields) {
        XCTAssertFalse(field.enabled);
    }
}

- (void)testAddressStackSharesTheStandardTextFieldLeadingColumn {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 760, 600)];
    window.rootViewController = [[UIViewController alloc] init];
    [window makeKeyAndVisible];
    SCTextFieldCell *name = [SCTextFieldCell cellWithText:@"Name"];
    name.textField.text = @"Device Name";
    SCIPAddressCell *address = (SCIPAddressCell *)[self editorForObject:[@{@"address": @"192.168.80.12"} mutableCopy]];
    [window.rootViewController.view addSubview:name];
    [window.rootViewController.view addSubview:address];
    @try {
        for (NSNumber *width in @[@320, @760, @320]) {
            for (SCControlCell *cell in @[name, address]) {
                cell.bounds = CGRectMake(0, 0, width.doubleValue, 60);
                [cell setNeedsLayout];
                [cell layoutIfNeeded];
            }

            CGRect firstOctet = [address.octetTextFields.firstObject convertRect:address.octetTextFields.firstObject.bounds toView:address.contentView];
            XCTAssertEqualWithAccuracy(firstOctet.origin.x, name.textField.frame.origin.x, 0.5, @"width %@", width);
            XCTAssertEqualWithAccuracy(address.control.frame.origin.x, name.control.frame.origin.x, 0.5);
            XCTAssertGreaterThanOrEqual(firstOctet.origin.x, CGRectGetMaxX(address.textLabel.frame) + address.controlMargin - 0.5);
            XCTAssertFalse(address.control.hasAmbiguousLayout);
        }
    }
    @finally {
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

- (void)testOctetsFitTheirDisplayedDigitsWithoutPaddingBesideDots {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 760, 600)];
    window.rootViewController = [[UIViewController alloc] init];
    [window makeKeyAndVisible];
    SCIPAddressCell *cell = [SCIPAddressCell cellWithText:@"IP Address"];
    [window.rootViewController.view addSubview:cell];
    @try {
        for (NSNumber *width in @[@320, @760, @320]) {
            cell.bounds = CGRectMake(0, 0, width.doubleValue, 60);
            for (NSNumber *readOnly in @[@NO, @YES]) {
                cell.readOnly = readOnly.boolValue;
                for (NSString *address in @[@"192.168.80.12", @"10.0.0.1", @"255.255.255.255", @"1.2.3.4"]) {
                    cell.ipAddress = address;
                    [cell setNeedsLayout];
                    [cell layoutIfNeeded];
                    UIStackView *stack = (UIStackView *)cell.octetTextFields.firstObject.superview;
                    XCTAssertEqual(stack.arrangedSubviews.count, 7u);
                    CGFloat previousMaxX = 0;
                    for (UIView *view in stack.arrangedSubviews) {
                        UILabel *reference = [[UILabel alloc] init];
                        if ([view isKindOfClass:UITextField.class]) {
                            UITextField *field = (UITextField *)view;
                            reference.text = field.text;
                            reference.font = field.font;
                        }
                        else {
                            UILabel *dot = (UILabel *)view;
                            XCTAssertEqualObjects(dot.font, [UIFont preferredFontForTextStyle:UIFontTextStyleBody]);
                            reference.text = dot.text;
                            reference.font = dot.font;
                        }

                        XCTAssertEqualWithAccuracy(view.frame.size.width, reference.intrinsicContentSize.width, 0.5, @"%@ %@", address, view);
                        XCTAssertEqualWithAccuracy(view.frame.origin.x, previousMaxX, 0.5);
                        XCTAssertFalse(view.hasAmbiguousLayout);
                        previousMaxX = CGRectGetMaxX(view.frame);
                    }
                }
            }
        }
    }
    @finally {
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

- (void)testOctetGeometryAndResponderNavigationAtNarrowAndWideWidths {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 760, 600)];
    UIViewController *controller = [[UIViewController alloc] init];
    window.rootViewController = controller;
    [window makeKeyAndVisible];
    SCIPAddressCell *cell = (SCIPAddressCell *)[self editorForObject:[@{@"address": @"255.255.255.255"} mutableCopy]];
    SCTableViewModel *model = [[SCTableViewModel alloc] init];
    SCTableViewSection *section = [SCTableViewSection sectionWithHeaderTitle:nil];
    [section addCell:cell];
    [model addSection:section];
    [controller.view addSubview:cell];
    @try {
        for (NSNumber *width in @[@320, @760, @320]) {
            cell.bounds = CGRectMake(0, 0, width.doubleValue, 60);
            [cell setNeedsLayout];
            [cell layoutIfNeeded];
            CGFloat previousMaxX = CGRectGetMaxX(cell.textLabel.frame);
            for (UITextField *field in cell.octetTextFields) {
                CGRect rect = [field convertRect:field.bounds toView:cell.contentView];
                XCTAssertGreaterThanOrEqual(rect.origin.x, previousMaxX);
                XCTAssertGreaterThanOrEqual(rect.size.width, [@"255" sizeWithAttributes:@{NSFontAttributeName: field.font}].width);
                XCTAssertLessThanOrEqual(CGRectGetMaxX(rect), CGRectGetWidth(cell.contentView.bounds));
                XCTAssertFalse(field.hasAmbiguousLayout, @"field=%@ intrinsic=%@ control=%@ controlIntrinsic=%@ horizontal=%@ vertical=%@", NSStringFromCGRect(field.frame), NSStringFromCGSize(field.intrinsicContentSize), NSStringFromCGRect(cell.control.frame), NSStringFromCGSize(cell.control.intrinsicContentSize), [field constraintsAffectingLayoutForAxis:UILayoutConstraintAxisHorizontal], [field constraintsAffectingLayoutForAxis:UILayoutConstraintAxisVertical]);
                previousMaxX = CGRectGetMaxX(rect);
            }
        }

        [cell.octetTextFields[0] becomeFirstResponder];
        XCTAssertTrue(cell.octetTextFields[0].isFirstResponder);
        [model moveToNextCellControl:NO];
        XCTAssertTrue(cell.octetTextFields[1].isFirstResponder);
        [model moveToPreviousCellControl:NO];
        XCTAssertTrue(cell.octetTextFields[0].isFirstResponder);
        XCTAssertTrue([cell resignFirstResponder]);
        for (UITextField *field in cell.octetTextFields) {
            XCTAssertFalse(field.isFirstResponder);
        }
    }
    @finally {
        [window endEditing:YES];
        window.hidden = YES;
        window.rootViewController = nil;
    }
}

@end
