@import XCTest;
@import CoreData;
@import STV;

@interface STVFailingManagedObjectContext : NSManagedObjectContext
@end

@implementation STVFailingManagedObjectContext

- (BOOL)hasChanges {
    return YES;
}

- (BOOL)save:(NSError **)error {
    if (error)
        *error = [NSError errorWithDomain:@"STVTests" code:700 userInfo:@{NSLocalizedDescriptionKey: @"Expected save failure"}];
    return NO;
}

@end

@interface SCCoreDataStoreTests : XCTestCase
@end

@implementation SCCoreDataStoreTests

- (SCEntityDefinition *)testEntityDefinition {
    NSAttributeDescription *nameAttribute = [[NSAttributeDescription alloc] init];
    nameAttribute.name = @"name";
    nameAttribute.attributeType = NSStringAttributeType;

    NSEntityDescription *entity = [[NSEntityDescription alloc] init];
    entity.name = @"Item";
    entity.managedObjectClassName = @"NSManagedObject";
    NSRelationshipDescription *parent = [[NSRelationshipDescription alloc] init];
    parent.name = @"parent";
    parent.destinationEntity = entity;
    parent.maxCount = 1;
    parent.optional = YES;
    entity.properties = @[nameAttribute, parent];

    NSManagedObjectModel *model = [[NSManagedObjectModel alloc] init];
    model.entities = @[entity];

    NSPersistentStoreCoordinator *coordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:model];
    NSError *error = nil;
    XCTAssertNotNil([coordinator addPersistentStoreWithType:NSInMemoryStoreType configuration:nil URL:nil options:nil error:&error]);
    XCTAssertNil(error);

    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    context.persistentStoreCoordinator = coordinator;

    return [SCEntityDefinition definitionWithEntityName:entity.name managedObjectContext:context propertyNamesString:@"name"];
}

- (void)testUniqueWithinGeneratedField {
    SCEntityDefinition *definition = [self testEntityDefinition];
    NSManagedObjectContext *context = definition.managedObjectContext;
    NSManagedObject * (^make)(NSString *) = ^NSManagedObject *(NSString *name) {
        NSManagedObject *item = [NSEntityDescription insertNewObjectForEntityForName:@"Item" inManagedObjectContext:context];
        [item setValue:name forKey:@"name"];
        return item;
    };
    NSManagedObject *first = make(@"First");
    NSManagedObject *second = make(@"Second");
    NSManagedObject *other = make(@"Taken");
    [other setValue:first forKey:@"parent"];
    XCTAssertTrue([context save:nil]);
    NSManagedObject *item = make(@"Mine");
    [item setValue:second forKey:@"parent"];
    SCPropertyDefinition *property = [definition propertyDefinitionWithName:@"name"];
    property.required = YES;
    definition.requireEditingModeToEditPropertyValues = NO;
    SCTextFieldCell * (^field)(NSString *) = ^SCTextFieldCell *(NSString *scope) {
        property.uniqueWithin = scope;
        SCTableViewModel *model = [[SCTableViewModel alloc] init];
        [model generateSectionsForObject:item withDefinition:definition];
        SCTextFieldCell *cell = (SCTextFieldCell *)[model cellWithBoundPropertyName:@"name"];
        XCTAssertNotNil(cell);
        cell.textField.text = @"Taken";
        return cell;
    };
    XCTAssertTrue(field(nil).valueIsValid);
    XCTAssertFalse(field(@"Item").valueIsValid);
    SCTextFieldCell *cell = field(@"parent");
    XCTAssertTrue(cell.valueIsValid);
    [item setValue:first forKey:@"parent"];
    XCTAssertFalse(cell.valueIsValid);
    cell.textField.text = @"Mine";
    XCTAssertTrue(cell.valueIsValid);
    cell.textField.text = @"taken";
    XCTAssertTrue(cell.valueIsValid);
    cell.textField.text = @"";
    XCTAssertFalse(cell.valueIsValid);
    NSManagedObject *pending = make(@"Pending");
    [pending setValue:first forKey:@"parent"];
    cell.textField.text = @"Pending";
    XCTAssertFalse(cell.valueIsValid);
    [context deleteObject:pending];
    XCTAssertTrue(cell.valueIsValid);
    XCTAssertFalse(field(@"typo").valueIsValid);
    cell.cellActions.valueIsValid = ^BOOL(SCTableViewCell *sender, NSIndexPath *indexPath) { return YES; };
    cell.textField.text = @"Taken";
    XCTAssertFalse(cell.valueIsValid);
    [item setValue:nil forKey:@"parent"];
    XCTAssertTrue(cell.valueIsValid);
    [other setValue:nil forKey:@"parent"];
    XCTAssertFalse(cell.valueIsValid);
    [other setValue:@"Changed" forKey:@"name"];
    XCTAssertTrue(cell.valueIsValid);
}

- (void)testUniqueStringUsesFirstFreeSuffix {
    NSMutableArray *names = [NSMutableArray arrayWithObjects:@"Song", @"Song (2)", nil];
    XCTAssertEqualObjects([SCUtilities uniqueStringForString:@"song" existingStrings:names], @"song");
    XCTAssertEqualObjects([SCUtilities uniqueStringForString:@"Song" existingStrings:names], @"Song (1)");
    for (int i = 1; i <= 10000; i++) {
        [names addObject:[NSString stringWithFormat:@"Song (%d)", i]];
    }
    XCTAssertEqualObjects([SCUtilities uniqueStringForString:@"Song" existingStrings:names], @"Song (10001)");
}

- (void)testCommitDataWithErrorReportsSaveFailureWithoutTerminatingHost {
    STVFailingManagedObjectContext *context = [[STVFailingManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    SCCoreDataStore *store = [[SCCoreDataStore alloc] initWithManagedObjectContext:context defaultEntityDefinition:nil];
    NSError *error = nil;

    BOOL success = [store commitDataWithError:&error];

    XCTAssertFalse(success);
    XCTAssertEqualObjects(error.domain, @"STVTests");
    XCTAssertEqualObjects(store.lastCommitError, error);
}

- (void)testCoreDataConvenienceMethodsAreOwnedByTheirClasses {
    SCEntityDefinition *definition = [self testEntityDefinition];
    NSPredicate *predicate = [NSPredicate predicateWithValue:YES];

    SCArrayOfObjectsCell *cell = [SCArrayOfObjectsCell cellWithEntityDefinition:definition];
    XCTAssertTrue([cell.dataStore isKindOfClass:[SCCoreDataStore class]]);

    NSMutableSet *relationshipItems = [NSMutableSet set];
    SCArrayOfObjectsCell *relationshipCell = [SCArrayOfObjectsCell cellWithBoundItemsSet:relationshipItems boundSetEntityDefinition:definition boundSetOwnsObjects:YES];
    XCTAssertTrue([relationshipCell.dataStore isKindOfClass:[SCCoreDataStore class]]);
    SCCoreDataStore *relationshipStore = (SCCoreDataStore *)relationshipCell.dataStore;
    XCTAssertEqual(relationshipStore.boundSet, relationshipItems);
    XCTAssertTrue(relationshipStore.boundSetOwnsStoreObjects);

    UITableView *tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    SCArrayOfObjectsModel *objectModel = [SCArrayOfObjectsModel modelWithTableView:tableView entityDefinition:definition filterPredicate:predicate];
    XCTAssertTrue([objectModel.dataStore isKindOfClass:[SCCoreDataStore class]]);
    XCTAssertTrue(objectModel.dataFetchOptions.filter);
    XCTAssertEqualObjects(objectModel.dataFetchOptions.filterPredicate, predicate);

    SCArrayOfObjectsSection *section = [SCArrayOfObjectsSection sectionWithHeaderTitle:@"Items" entityDefinition:definition filterPredicate:predicate];
    XCTAssertTrue([section.dataStore isKindOfClass:[SCCoreDataStore class]]);
    XCTAssertTrue(section.dataFetchOptions.filter);
    XCTAssertEqualObjects(section.dataFetchOptions.filterPredicate, predicate);

    SCObjectSelectionAttributes *attributes = [SCObjectSelectionAttributes attributesWithObjectsEntityDefinition:definition usingPredicate:predicate allowMultipleSelection:YES allowNoSelection:YES];
    XCTAssertTrue([attributes.selectionItemsStore isKindOfClass:[SCCoreDataStore class]]);
    XCTAssertTrue(attributes.selectionItemsFetchOptions.filter);
    XCTAssertEqualObjects(attributes.selectionItemsFetchOptions.filterPredicate, predicate);
    XCTAssertTrue(attributes.allowMultipleSelection);
    XCTAssertTrue(attributes.allowNoSelection);
}

@end
