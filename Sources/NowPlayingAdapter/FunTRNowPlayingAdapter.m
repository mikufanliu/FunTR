//
// FunTRNowPlayingAdapter.m — MediaRemote Now Playing helper loaded via /usr/bin/perl
//
// macOS 15.4+ restricts MediaRemote.framework metadata queries for third-party
// binaries, while Apple platform binaries such as /usr/bin/perl still receive
// full Now Playing dictionaries (title, artist, album, artwork, duration,
// elapsedTime, playbackRate, bundleIdentifier).
//
// Compiled into Contents/Frameworks/libFunTRNowPlaying.dylib by packaging/build-app.sh
// and invoked through Contents/Resources/now-playing.pl.
//

#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*MRMediaRemoteGetNowPlayingInfoFn)(dispatch_queue_t queue, void (^completion)(CFDictionaryRef info));
typedef void (*MRMediaRemoteGetNowPlayingApplicationIsPlayingFn)(dispatch_queue_t queue, void (^completion)(Boolean isPlaying));
typedef void (*MRMediaRemoteGetNowPlayingClientFn)(dispatch_queue_t queue, void (^completion)(id client));
typedef void (*MRMediaRemoteRegisterForNowPlayingNotificationsFn)(dispatch_queue_t queue);

static void *gMediaRemote = NULL;
static MRMediaRemoteGetNowPlayingInfoFn pGetInfo = NULL;
static MRMediaRemoteGetNowPlayingApplicationIsPlayingFn pGetIsPlaying = NULL;
static MRMediaRemoteGetNowPlayingClientFn pGetClient = NULL;
static MRMediaRemoteRegisterForNowPlayingNotificationsFn pRegisterNotifs = NULL;

static BOOL loadMediaRemote(void) {
    if (gMediaRemote != NULL) {
        return pGetInfo != NULL;
    }
    gMediaRemote = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (gMediaRemote == NULL) {
        return NO;
    }
    pGetInfo = (MRMediaRemoteGetNowPlayingInfoFn)dlsym(gMediaRemote, "MRMediaRemoteGetNowPlayingInfo");
    pGetIsPlaying = (MRMediaRemoteGetNowPlayingApplicationIsPlayingFn)dlsym(gMediaRemote, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    pGetClient = (MRMediaRemoteGetNowPlayingClientFn)dlsym(gMediaRemote, "MRMediaRemoteGetNowPlayingClient");
    pRegisterNotifs = (MRMediaRemoteRegisterForNowPlayingNotificationsFn)dlsym(gMediaRemote, "MRMediaRemoteRegisterForNowPlayingNotifications");
    return pGetInfo != NULL;
}

static NSString *safeString(NSDictionary *dict, NSString *key) {
    id v = dict[key];
    if ([v isKindOfClass:[NSString class]]) {
        return (NSString *)v;
    }
    return nil;
}

static NSNumber *safeNumber(NSDictionary *dict, NSString *key) {
    id v = dict[key];
    if ([v isKindOfClass:[NSNumber class]]) {
        return (NSNumber *)v;
    }
    return nil;
}

static void emitSnapshot(dispatch_queue_t q, void (^done)(void)) {
    if (!loadMediaRemote()) {
        printf("{}\n");
        fflush(stdout);
        if (done) {
            done();
        }
        return;
    }

    dispatch_group_t group = dispatch_group_create();
    __block NSDictionary *infoDict = nil;
    __block BOOL isPlayingFlag = NO;
    __block NSString *bundleID = nil;
    __block NSString *appName = nil;

    dispatch_group_enter(group);
    pGetInfo(q, ^(CFDictionaryRef info) {
        if (info != NULL) {
            infoDict = [(__bridge NSDictionary *)info copy];
        }
        dispatch_group_leave(group);
    });

    if (pGetIsPlaying != NULL) {
        dispatch_group_enter(group);
        pGetIsPlaying(q, ^(Boolean playing) {
            isPlayingFlag = playing ? YES : NO;
            dispatch_group_leave(group);
        });
    }

    if (pGetClient != NULL) {
        dispatch_group_enter(group);
        pGetClient(q, ^(id client) {
            if (client != nil) {
                SEL bidSel = NSSelectorFromString(@"bundleIdentifier");
                if ([client respondsToSelector:bidSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    id val = [client performSelector:bidSel];
#pragma clang diagnostic pop
                    if ([val isKindOfClass:[NSString class]]) {
                        bundleID = [(NSString *)val copy];
                    }
                }
                SEL nameSel = NSSelectorFromString(@"displayName");
                if ([client respondsToSelector:nameSel]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    id val = [client performSelector:nameSel];
#pragma clang diagnostic pop
                    if ([val isKindOfClass:[NSString class]]) {
                        appName = [(NSString *)val copy];
                    }
                }
            }
            dispatch_group_leave(group);
        });
    }

    dispatch_group_notify(group, q, ^{
        @autoreleasepool {
            NSMutableDictionary *out = [NSMutableDictionary dictionary];
            out[@"isPlaying"] = @(isPlayingFlag);

            if (bundleID.length > 0) {
                out[@"bundleIdentifier"] = bundleID;
            }
            if (appName.length > 0) {
                out[@"appName"] = appName;
            }

            if (infoDict != nil) {
                NSString *title = safeString(infoDict, @"kMRMediaRemoteNowPlayingInfoTitle");
                NSString *artist = safeString(infoDict, @"kMRMediaRemoteNowPlayingInfoArtist");
                NSString *album = safeString(infoDict, @"kMRMediaRemoteNowPlayingInfoAlbum");
                NSNumber *duration = safeNumber(infoDict, @"kMRMediaRemoteNowPlayingInfoDuration");
                NSNumber *elapsed = safeNumber(infoDict, @"kMRMediaRemoteNowPlayingInfoElapsedTime");
                NSNumber *rate = safeNumber(infoDict, @"kMRMediaRemoteNowPlayingInfoPlaybackRate");
                id tsObj = infoDict[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                id artObj = infoDict[@"kMRMediaRemoteNowPlayingInfoArtworkData"];

                if (title.length > 0) {
                    out[@"title"] = title;
                }
                if (artist.length > 0) {
                    out[@"artist"] = artist;
                }
                if (album.length > 0) {
                    out[@"album"] = album;
                }
                if (duration != nil) {
                    out[@"duration"] = duration;
                }
                if (elapsed != nil) {
                    out[@"elapsedTime"] = elapsed;
                }
                if (rate != nil) {
                    out[@"playbackRate"] = rate;
                    if (!isPlayingFlag && rate.doubleValue > 0.0) {
                        out[@"isPlaying"] = @(YES);
                    }
                }
                if ([tsObj isKindOfClass:[NSDate class]]) {
                    out[@"timestamp"] = @([(NSDate *)tsObj timeIntervalSince1970]);
                }
                if ([artObj isKindOfClass:[NSData class]] && [(NSData *)artObj length] > 0) {
                    out[@"artworkBase64"] = [(NSData *)artObj base64EncodedStringWithOptions:0];
                }
            }

            NSError *err = nil;
            NSData *json = [NSJSONSerialization dataWithJSONObject:out options:0 error:&err];
            if (json != nil && err == nil) {
                fwrite(json.bytes, 1, json.length, stdout);
                fputc('\n', stdout);
                fflush(stdout);
            } else {
                printf("{}\n");
                fflush(stdout);
            }
            if (done) {
                done();
            }
        }
    });
}

__attribute__((visibility("default")))
void funtr_now_playing_get(void) {
    @autoreleasepool {
        dispatch_queue_t q = dispatch_queue_create("com.funtr.nowplaying.get", DISPATCH_QUEUE_SERIAL);
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        emitSnapshot(q, ^{
            dispatch_semaphore_signal(sem);
        });
        dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)));
    }
}

__attribute__((visibility("default")))
void funtr_now_playing_watch(void) {
    @autoreleasepool {
        if (!loadMediaRemote()) {
            printf("{}\n");
            fflush(stdout);
            return;
        }
        dispatch_queue_t q = dispatch_queue_create("com.funtr.nowplaying.watch", DISPATCH_QUEUE_SERIAL);
        if (pRegisterNotifs != NULL) {
            pRegisterNotifs(q);
        }

        __block BOOL scheduled = NO;
        void (^triggerEmit)(void) = ^{
            dispatch_async(q, ^{
                if (scheduled) {
                    return;
                }
                scheduled = YES;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), q, ^{
                    scheduled = NO;
                    emitSnapshot(q, nil);
                });
            });
        };

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        NSArray<NSString *> *names = @[
            @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
            @"kMRMediaRemoteNowPlayingPlaybackQueueDidChangeNotification"
        ];
        for (NSString *name in names) {
            [nc addObserverForName:name object:nil queue:nil usingBlock:^(__unused NSNotification *note) {
                triggerEmit();
            }];
        }

        // Initial snapshot + lightweight periodic heartbeat (every 2.5s) to catch
        // seek / elapsed-time jumps even if a player doesn't emit a notification.
        emitSnapshot(q, nil);
        dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, q);
        dispatch_source_set_timer(timer,
                                  dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                                  (uint64_t)(2.5 * NSEC_PER_SEC),
                                  (uint64_t)(0.25 * NSEC_PER_SEC));
        dispatch_source_set_event_handler(timer, ^{
            emitSnapshot(q, nil);
        });
        dispatch_resume(timer);

        CFRunLoopRun();
    }
}
