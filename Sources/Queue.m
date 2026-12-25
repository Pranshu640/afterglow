// macOS supplies a queue snapshot for some players. Only read titles and artists.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
void adapter_queue(void) {
    @autoreleasepool {
        NSMutableArray *songs = [NSMutableArray new];
        @try {
            dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
            Class c = NSClassFromString(@"MRNowPlayingRequest");
            if ([c respondsToSelector:NSSelectorFromString(@"localPlaybackQueue")]) {
                id q = [c valueForKey:@"localPlaybackQueue"];
                id current = [c valueForKey:@"localNowPlayingItem"];
                for (id item in [q valueForKey:@"contentItems"]) {
                    id m = [item valueForKey:@"metadata"];
                    NSString *title = [m valueForKey:@"title"];
                    if (title.length) [songs addObject:@{@"title":title,
                        @"artist":[m valueForKey:@"trackArtistName"] ?: @"",
                        @"isCurrent":@([[item valueForKey:@"identifier"] isEqual:[current valueForKey:@"identifier"]])}];
                }
            }
        } @catch (NSException *e) { [songs removeAllObjects]; }
        NSData *d = [NSJSONSerialization dataWithJSONObject:songs options:0 error:nil];
        fwrite(d.bytes, 1, d.length, stdout);
        fflush(stdout);
    }
}
