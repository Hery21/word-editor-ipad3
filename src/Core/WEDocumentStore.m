#import "WEDocumentStore.h"

#import "WEConvert.h"
#import "WEDocument.h"

@implementation WEStoredDocument
@synthesize identifier = _identifier, title = _title, date = _date, position = _position;
@end

@implementation WEDocumentStore

+ (instancetype)storeAtPath:(NSString *)root {
    WEDocumentStore *store = [[WEDocumentStore alloc] init];
    store->_root = [root copy];
    return store;
}

- (NSString *)indexPath {
    return [_root stringByAppendingPathComponent:@"docs.json"];
}

- (NSString *)folderOf:(NSString *)identifier {
    return
        [[_root stringByAppendingPathComponent:@"Docs"] stringByAppendingPathComponent:identifier];
}

- (NSString *)pathOfDocument:(NSString *)identifier {
    return [[self folderOf:identifier] stringByAppendingPathComponent:@"current.docx"];
}

/// identifier -> {title, date, position}
- (NSMutableDictionary *)index {
    NSData *data = [NSData dataWithContentsOfFile:[self indexPath]];
    id read = data ? [NSJSONSerialization JSONObjectWithData:data
                                                     options:NSJSONReadingMutableContainers
                                                       error:NULL]
                   : nil;
    return [read isKindOfClass:[NSDictionary class]] ? read : [NSMutableDictionary dictionary];
}

- (BOOL)writeIndex:(NSDictionary *)index {
    NSData *data = [NSJSONSerialization dataWithJSONObject:index options:0 error:NULL];
    return [data writeToFile:[self indexPath] atomically:YES];
}

static NSInteger NewestFirst(id a, id b, void *context) {
    return [[(WEStoredDocument *)b date] compare:[(WEStoredDocument *)a date]];
}

- (NSArray<WEStoredDocument *> *)documents {
    NSDictionary *index = [self index];
    NSMutableArray *found = [NSMutableArray array];
    for (NSString *identifier in index) {
        NSDictionary *entry = [index objectForKey:identifier];
        WEStoredDocument *d = [[WEStoredDocument alloc] init];
        d.identifier = identifier;
        d.title = [entry objectForKey:@"title"];
        d.date = [NSDate dateWithTimeIntervalSince1970:[[entry objectForKey:@"date"] doubleValue]];
        d.position = [[entry objectForKey:@"position"] integerValue];
        [found addObject:d];
    }
    [found sortUsingFunction:NewestFirst context:NULL];
    return found;
}

- (NSString *)importFile:(NSString *)path message:(NSString **)why {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) {
        if (why)
            *why = @"The file could not be read.";
        return nil;
    }
    if (![WEDocument documentWithData:data message:why])
        return nil;
    NSString *identifier =
        [self addDocument:data title:[[path lastPathComponent] stringByDeletingPathExtension]];
    if (!identifier && why)
        *why = @"The document could not be stored. The iPad may be full.";
    return identifier;
}

- (NSString *)addDocument:(NSData *)data title:(NSString *)title {
    NSString *identifier = [[NSProcessInfo processInfo] globallyUniqueString];
    NSString *folder = [self folderOf:identifier];
    NSMutableDictionary *index = [self index];
    [index setObject:@{
        @"title" : title,
        @"date" : [NSNumber numberWithDouble:[[NSDate date] timeIntervalSince1970]],
        @"position" : [NSNumber numberWithInt:0]
    }
              forKey:identifier];
    BOOL stored = [[NSFileManager defaultManager] createDirectoryAtPath:folder
                                            withIntermediateDirectories:YES
                                                             attributes:nil
                                                                  error:NULL] &&
                  [data writeToFile:[folder stringByAppendingPathComponent:@"original.docx"]
                         atomically:YES] &&
                  [data writeToFile:[self pathOfDocument:identifier] atomically:YES] &&
                  [self writeIndex:index];
    if (!stored) {
        [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
        return nil;
    }
    return identifier;
}

- (NSString *)addConverted:(NSData *)docx
                     title:(NSString *)title
                    source:(NSData *)source
                 extension:(NSString *)extension {
    NSString *kind = extension.lowercaseString;
    if (![kind isEqualToString:@"odt"] && ![kind isEqualToString:@"rtf"])
        return nil;
    NSString *identifier = [self addDocument:docx title:title];
    if (!identifier)
        return nil;
    NSString *path = [[self folderOf:identifier]
        stringByAppendingPathComponent:[@"source." stringByAppendingString:kind]];
    if (![source writeToFile:path atomically:YES]) {
        [self removeDocument:identifier];
        return nil;
    }
    return identifier;
}

- (NSString *)sourceOfDocument:(NSString *)identifier {
    NSString *const kinds[] = {@"odt", @"rtf"};
    for (int i = 0; i < 2; i++) {
        NSString *path = [[self folderOf:identifier]
            stringByAppendingPathComponent:[@"source." stringByAppendingString:kinds[i]]];
        if ([[NSFileManager defaultManager] fileExistsAtPath:path])
            return path;
    }
    return nil;
}

- (NSArray<NSString *> *)convertiblesInFolder:(NSString *)folder {
    NSArray *names = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL]
        sortedArrayUsingSelector:@selector(compare:)];
    NSMutableArray *found = [NSMutableArray array];
    for (NSString *name in names)
        if (WEIsConvertible(name))
            [found addObject:[folder stringByAppendingPathComponent:name]];
    return found;
}

- (NSArray<NSString *> *)importFolder:(NSString *)folder {
    NSFileManager *files = [NSFileManager defaultManager];
    NSMutableArray *refused = [NSMutableArray array];
    for (NSString *name in [files contentsOfDirectoryAtPath:folder error:NULL]) {
        if (![[[name pathExtension] lowercaseString] isEqualToString:@"docx"])
            continue;
        NSString *path = [folder stringByAppendingPathComponent:name];
        NSString *why = nil;
        if ([self importFile:path message:&why]) {
            [files removeItemAtPath:path error:NULL];
        } else {
            [files moveItemAtPath:path
                           toPath:[path stringByAppendingString:@".refused"]
                            error:NULL];
            [refused addObject:[NSString stringWithFormat:@"%@: %@", name, why]];
        }
    }
    return refused;
}

- (void)set:(id)value forKey:(NSString *)key ofDocument:(NSString *)identifier {
    NSMutableDictionary *index = [self index];
    NSMutableDictionary *entry =
        [NSMutableDictionary dictionaryWithDictionary:[index objectForKey:identifier]];
    if (![index objectForKey:identifier])
        return;
    [entry setObject:value forKey:key];
    [index setObject:entry forKey:identifier];
    [self writeIndex:index];
}

- (void)renameDocument:(NSString *)identifier to:(NSString *)title {
    [self set:title forKey:@"title" ofDocument:identifier];
}

- (void)setPosition:(NSInteger)position ofDocument:(NSString *)identifier {
    [self set:[NSNumber numberWithInteger:position] forKey:@"position" ofDocument:identifier];
}

- (void)removeDocument:(NSString *)identifier {
    NSMutableDictionary *index = [self index];
    [index removeObjectForKey:identifier];
    if ([self writeIndex:index])
        [[NSFileManager defaultManager] removeItemAtPath:[self folderOf:identifier] error:NULL];
}

- (NSString *)recoveryPathOfDocument:(NSString *)identifier {
    return [[self folderOf:identifier] stringByAppendingPathComponent:@"recovery.plist"];
}

- (NSString *)versionsFolderOfDocument:(NSString *)identifier {
    return [[self folderOf:identifier] stringByAppendingPathComponent:@"versions"];
}

- (NSArray<NSString *> *)versionsOfDocument:(NSString *)identifier {
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *folder = [self versionsFolderOfDocument:identifier];
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *name in [files contentsOfDirectoryAtPath:folder error:NULL])
        if ([name hasSuffix:@".docx"])
            [names addObject:name];
    [names sortUsingSelector:@selector(compare:)];
    NSMutableArray *paths = [NSMutableArray array];
    for (NSString *name in [names reverseObjectEnumerator])
        [paths addObject:[folder stringByAppendingPathComponent:name]];
    NSString *original =
        [[self folderOf:identifier] stringByAppendingPathComponent:@"original.docx"];
    if ([files fileExistsAtPath:original])
        [paths addObject:original];
    return paths;
}

- (BOOL)restoreVersion:(NSString *)path ofDocument:(NSString *)identifier {
    NSData *wanted = [NSData dataWithContentsOfFile:path];
    if (!wanted)
        return NO;
    NSString *current = [self pathOfDocument:identifier];
    NSData *now = [NSData dataWithContentsOfFile:current];
    NSString *folder = [self versionsFolderOfDocument:identifier];
    NSString *name =
        [NSString stringWithFormat:@"%013lld.docx",
                                   (long long)([[NSDate date] timeIntervalSince1970] * 1000)];
    if (now && !([[NSFileManager defaultManager] createDirectoryAtPath:folder
                                           withIntermediateDirectories:YES
                                                            attributes:nil
                                                                 error:NULL] &&
                 [now writeToFile:[folder stringByAppendingPathComponent:name] atomically:YES]))
        return NO;
    return [wanted writeToFile:current atomically:YES];
}

- (void)touchDocument:(NSString *)identifier {
    [self set:[NSNumber numberWithDouble:[[NSDate date] timeIntervalSince1970]]
            forKey:@"date"
        ofDocument:identifier];
}

@end
