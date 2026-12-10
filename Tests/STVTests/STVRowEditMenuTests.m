@import XCTest;
@import STV;

@interface STVRowEditMenuTests : XCTestCase
@end

@implementation STVRowEditMenuTests

- (NSArray<UIEditMenuInteraction *> *)interactionsInTable:(UITableView *)table ownedBy:(SCTableViewModel *)model {
    NSMutableArray<UIEditMenuInteraction *> *interactions = [NSMutableArray array];
    for (id interaction in table.interactions) {
        if ([interaction isKindOfClass:UIEditMenuInteraction.class] && ((UIEditMenuInteraction *)interaction).delegate == (id)model) {
            [interactions addObject:interaction];
        }

    }

    return interactions;
}

- (NSArray<UILongPressGestureRecognizer *> *)longPressRecognizersInTable:(UITableView *)table ownedBy:(SCTableViewModel *)model {
    NSMutableArray<UILongPressGestureRecognizer *> *recognizers = [NSMutableArray array];
    for (UIGestureRecognizer *gesture in table.gestureRecognizers) {
        if ([gesture isKindOfClass:UILongPressGestureRecognizer.class] && gesture.delegate == (id)model) {
            [recognizers addObject:(UILongPressGestureRecognizer *)gesture];
        }

    }

    return recognizers;
}

- (UIMenu *)menuWithCommand:(NSString *)title {
    return [UIMenu menuWithChildren:@[[UIAction actionWithTitle:title image:nil identifier:nil handler:^(__kindof UIAction *action) {}]]];
}

- (UIMenu *)menuForPoint:(CGPoint)point interaction:(UIEditMenuInteraction *)interaction {
    UIEditMenuConfiguration *configuration = [UIEditMenuConfiguration configurationWithIdentifier:nil sourcePoint:point];
    UIAction *suggestion = [UIAction actionWithTitle:@"System suggestion" image:nil identifier:nil handler:^(__kindof UIAction *action) {}];
    return [interaction.delegate editMenuInteraction:interaction menuForConfiguration:configuration suggestedActions:@[suggestion]];
}

- (void)testModernProviderUsesVisibleRowAndFirstConfiguredScope {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 390, 844)];
    UIViewController *owner = [UIViewController new];
    window.rootViewController = owner;
    [window makeKeyAndVisible];
    UITableView *table = [[UITableView alloc] initWithFrame:owner.view.bounds];
    [owner.view addSubview:table];
    SCTableViewModel *model = [SCTableViewModel modelWithTableView:table];
    SCTableViewSection *section = [SCTableViewSection sectionWithHeaderTitle:nil];
    SCTableViewCell *first = [SCTableViewCell cellWithText:@"First"];
    SCTableViewCell *second = [SCTableViewCell cellWithText:@"Second"];
    [section addCell:first];
    [section addCell:second];
    [model addSection:section];
    [table reloadData];
    [table layoutIfNeeded];
    NSIndexPath *firstPath = [NSIndexPath indexPathForRow:0 inSection:0];
    NSIndexPath *secondPath = [NSIndexPath indexPathForRow:1 inSection:0];
    [table selectRowAtIndexPath:firstPath animated:NO scrollPosition:UITableViewScrollPositionNone];
    XCTAssertEqual([table cellForRowAtIndexPath:secondPath], second);
    CGRect row = [table rectForRowAtIndexPath:secondPath];
    CGPoint point = CGPointMake(CGRectGetMidX(row), CGRectGetMidY(row));
    UIEditMenuInteraction *interaction = [self interactionsInTable:table ownedBy:model].firstObject;
    XCTAssertNotNil(interaction);

    UIMenu *modelMenu = [self menuWithCommand:@"Model"];
    UIMenu *sectionMenu = [self menuWithCommand:@"Section"];
    UIMenu *cellMenu = [self menuWithCommand:@"Cell"];
    __block NSUInteger modelCalls = 0;
    __block NSUInteger sectionCalls = 0;
    model.cellActions.editMenu = ^UIMenu *(SCTableViewCell *cell, NSIndexPath *path) {
        XCTAssertEqual(cell, second);
        XCTAssertEqualObjects(path, secondPath);
        modelCalls++;
        return modelMenu;
    };
    section.cellActions.editMenu = ^UIMenu *(SCTableViewCell *cell, NSIndexPath *path) {
        XCTAssertEqual(cell, second);
        XCTAssertEqualObjects(path, secondPath);
        sectionCalls++;
        return sectionMenu;
    };
    second.cellActions.editMenu = ^UIMenu *(SCTableViewCell *cell, NSIndexPath *path) {
        XCTAssertEqual(cell, second);
        XCTAssertEqualObjects(path, secondPath);
        return cellMenu;
    };
    XCTAssertEqual([self menuForPoint:point interaction:interaction], cellMenu);
    second.cellActions.editMenu = ^UIMenu *(SCTableViewCell *cell, NSIndexPath *path) { return nil; };
    UIMenu *suppressed = [self menuForPoint:point interaction:interaction];
    XCTAssertNotNil(suppressed, @"UIKit treats a nil delegate result as its default menu");
    XCTAssertEqual(suppressed.children.count, 0u);
    XCTAssertEqual(sectionCalls, 0u);
    XCTAssertEqual(modelCalls, 0u);
    second.cellActions.editMenu = nil;
    XCTAssertEqual([self menuForPoint:point interaction:interaction], sectionMenu);
    section.cellActions.editMenu = nil;
    XCTAssertEqual([self menuForPoint:point interaction:interaction], modelMenu);
    XCTAssertEqual(sectionCalls, 1u);
    XCTAssertEqual(modelCalls, 1u);
    XCTAssertEqualObjects(table.indexPathForSelectedRow, firstPath);

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(20, 0, 100, CGRectGetHeight(row));
    [second.contentView addSubview:button];
    CGPoint buttonPoint = [button convertPoint:CGPointMake(30, 20) toView:table];
    XCTAssertEqual([self menuForPoint:buttonPoint interaction:interaction].children.count, 0u);
    XCTAssertEqual([self menuForPoint:CGPointMake(point.x, CGRectGetMaxY(row) + 10) interaction:interaction].children.count, 0u);
    XCTAssertEqual(modelCalls, 1u);

    __block NSUInteger legacyCalls = 0;
    model.cellActions.shouldShowMenu = ^BOOL(SCTableViewCell *cell, NSIndexPath *path) {
        legacyCalls++;
        return YES;
    };
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    XCTAssertFalse([(id<UITableViewDelegate>)model tableView:table shouldShowMenuForRowAtIndexPath:secondPath]);
    XCTAssertEqual(legacyCalls, 0u);
    model.cellActions.editMenu = nil;
    XCTAssertTrue([(id<UITableViewDelegate>)model tableView:table shouldShowMenuForRowAtIndexPath:secondPath]);
#pragma clang diagnostic pop
    XCTAssertEqual(legacyCalls, 1u);
    window.hidden = YES;
}

- (void)testTableRebindingAndSearchOwnOneInteractionPerTable {
    UITableView *first = [UITableView new];
    UITableView *second = [UITableView new];
    SCArrayOfObjectsModel *model = [SCArrayOfObjectsModel modelWithTableView:first];
    UIEditMenuInteraction *original = [self interactionsInTable:first ownedBy:model].firstObject;
    XCTAssertNotNil(original);
    UILongPressGestureRecognizer *originalPress = [self longPressRecognizersInTable:first ownedBy:model].firstObject;
    XCTAssertNotNil(originalPress);
    XCTAssertEqualObjects(originalPress.allowedTouchTypes, (@[@(UITouchTypeDirect)]));
    XCTAssertTrue(originalPress.cancelsTouchesInView);
    model.tableView = first;
    XCTAssertEqual([self interactionsInTable:first ownedBy:model].count, 1u);
    XCTAssertEqual([self interactionsInTable:first ownedBy:model].firstObject, original);
    XCTAssertEqual([self longPressRecognizersInTable:first ownedBy:model].count, 1u);
    XCTAssertEqual([self longPressRecognizersInTable:first ownedBy:model].firstObject, originalPress);
    model.enableSearchController = YES;
    UITableView *results = ((UITableViewController *)model.searchController.searchResultsController).tableView;
    XCTAssertNotEqual(first, results);
    XCTAssertEqual([self interactionsInTable:results ownedBy:model].count, 1u);
    XCTAssertEqual([self longPressRecognizersInTable:results ownedBy:model].count, 1u);
    model.tableView = second;
    XCTAssertEqual([self interactionsInTable:first ownedBy:model].count, 0u);
    XCTAssertNil(original.view);
    XCTAssertNil(originalPress.view);
    XCTAssertEqual([self interactionsInTable:second ownedBy:model].count, 1u);
    XCTAssertEqual([self interactionsInTable:results ownedBy:model].count, 1u);
    model.tableView = nil;
    XCTAssertEqual([self interactionsInTable:second ownedBy:model].count, 0u);
    XCTAssertEqual([self interactionsInTable:results ownedBy:model].count, 0u);
    model.tableView = second;
    XCTAssertEqual([self interactionsInTable:results ownedBy:model].count, 1u);
    model.enableSearchController = NO;
    XCTAssertEqual([self interactionsInTable:results ownedBy:model].count, 0u);
    XCTAssertEqual([self longPressRecognizersInTable:results ownedBy:model].count, 0u);
    model.tableView = nil;
    XCTAssertEqual([self interactionsInTable:second ownedBy:model].count, 0u);
}

- (void)testModelDeallocationDetachesInteractionAndGestureFromLiveTable {
    UITableView *table = [UITableView new];
    SCTableViewModel *model = [SCTableViewModel modelWithTableView:table];
    __weak SCTableViewModel *weakModel = model;
    UIEditMenuInteraction *interaction = [self interactionsInTable:table ownedBy:model].firstObject;
    UILongPressGestureRecognizer *gesture = [self longPressRecognizersInTable:table ownedBy:model].firstObject;
    XCTAssertNotNil(interaction);
    XCTAssertNotNil(gesture);
    model = nil;
    XCTAssertNil(weakModel);
    XCTAssertNil(interaction.view);
    XCTAssertNil(gesture.view);
}

- (void)testEditMenuParticipatesInCellActionMerge {
    SCCellActions *source = [SCCellActions new];
    SCCellActions *destination = [SCCellActions new];

    UIMenu *sourceMenu = [self menuWithCommand:@"Source"];
    UIMenu *originalMenu = [self menuWithCommand:@"Original"];
    source.editMenu = ^UIMenu *(SCTableViewCell *cell, NSIndexPath *path) { return sourceMenu; };
    destination.editMenu = ^UIMenu *(SCTableViewCell *cell, NSIndexPath *path) { return originalMenu; };
    SCTableViewCell *cell = [SCTableViewCell new];
    NSIndexPath *path = [NSIndexPath indexPathForRow:0 inSection:0];
    [destination setActionsTo:source overrideExisting:NO];
    XCTAssertEqual(destination.editMenu(cell, path), originalMenu);
    [destination setActionsTo:source overrideExisting:YES];
    XCTAssertEqual(destination.editMenu(cell, path), sourceMenu);
}

@end
