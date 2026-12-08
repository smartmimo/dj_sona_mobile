(() => {
    const originalFetch = window.fetch;

    window.fetchArgs = null;
    var done = false;
    window.fetch = function (...args) {
        if (args[0].toString().endsWith('query') && !done) {
            done = true;
            // console.log("[REQUEST] Found url:", args[0])
            window.fetchArgs = args;
            // console.log("[REQUEST] sending ready...")
            // console.log(args[0], args[1])

            console.log(JSON.stringify({
                url: args[0],
                args1: args[1].headers
            }, null, 2))

            FlutterLog.postMessage(JSON.stringify({
                type: 'ready',
                data: {
                    url: args[0],
                    headers: args[1].headers
                    // headers: Object.fromEntries(args[1].headers)
                }
            }));
            // console.log("[REQUEST] Saved args:", fetchArgs)
        }
        return originalFetch.apply(this, args);
    };

    const MAX_CONCURRENT = 10;
    let active = 0;
    const waiting = [];

    async function limited(fn) {
        if (active >= MAX_CONCURRENT) {
            await new Promise(resolve => waiting.push(resolve)); // slot is handed over to us
        } else {
            active++;
        }
        try {
            return await fn();
        } finally {
            const next = waiting.shift();
            if (next) next();   // pass the slot on
            else active--;
        }
    }

    async function fetchPage(query, sha256, arrayPath, variables, offset, retries = 3) {
        for (let attempt = 1; attempt <= retries; attempt++) {
            try {
                console.log("[REQUEST] Fetching page with offset:", offset);
                const [url, options = {}] = window.fetchArgs;
                const response = await limited(() => originalFetch(url, {
                    ...options,
                    body: JSON.stringify({
                        variables: { ...variables, offset },
                        operationName: query,
                        extensions: { persistedQuery: { version: 1, sha256Hash: sha256 } }
                    })
                }));
                const res = await response.json();
                return arrayPath(res);
            } catch (e) {
                console.log(`[REQUEST] Error (attempt ${attempt}/${retries}):`, e);
            }
        }
        return null;
    }

    sendRequest = async function (query, sha256Map, arrayPath, cleanUpItems, variables = {}, processResults = (items, ..._) => items) {
        if (!query || !sha256Map) return [];
        const sha256 = sha256Map[query];
        if (!sha256) {
            console.warn("[REQUEST] No hash found for query:", query);
            return;
        }
        console.log("[REQUEST] Start:", query, sha256, JSON.stringify(variables, null, 2));

        // 1. First page (sequential) – gives us totalCount and the page size
        const first = await fetchPage(query, sha256, arrayPath, variables, 0);
        if (!first || !first.items?.length) return [];

        const pageSize = first.items.length;
        const totalCount = first.totalCount;
        const startOffset = first.pagingInfo.offset + pageSize;

        // 2. Remaining pages, all at once
        const offsets = [];
        for (let o = startOffset; o < totalCount; o += pageSize) offsets.push(o);

        const pages = await Promise.all([
            Promise.resolve(first),
            ...offsets.map(o => fetchPage(query, sha256, arrayPath, variables, o))
        ]);

        // 3. Process every page's items in parallel (order is preserved)
        const processed = await Promise.all(
            pages
                .filter(p => p?.items?.length)
                .map(p => processResults(p.items, query, sha256Map, arrayPath, cleanUpItems, variables))
        );

        console.log("[REQUEST] End:", query, sha256, JSON.stringify(variables, null, 2));
        return processed.flat().map(cleanUpItems);
    };

    async function detectFoldersFromPayloadAndFetchChildrenPlaylistsAndTracks(items, query, sha256Map, arrayPath, cleanUpItems, variables) {
        const results = await Promise.all(items.map(async (item) => {
            if (!item.item.data.uri) return null;

            if (item.item.data.__typename == "Folder") {
                item.item.data["entries"] = await sendRequest(
                    query, sha256Map, arrayPath, cleanUpItems,
                    { ...variables, folderUri: item.item.data.uri },
                    detectFoldersFromPayloadAndFetchChildrenPlaylistsAndTracks
                );
            } else {
                item.item.data["tracks"] = await sendRequest(
                    'fetchPlaylist', sha256Map,
                    (res) => res.data.playlistV2.content, cleanUpTracks,
                    { enableWatchFeedEntrypoint: false, includeEpisodeContentRatingsV2: false, uri: item.item.data.uri }
                );
            }
            return item;
        }));
        return results.filter(Boolean);
    }

    window.getData = async function (sha256Map) {
        FlutterLog.postMessage(JSON.stringify({
            type: 'result',
            query: 'libraryV3',
            data: {
                items: await sendRequest(
                    'libraryV3', sha256Map,
                    (res) => res.data.me.libraryV3,
                    cleanUpPlaylistsAndFolders,
                    { filters: ['Playlists'] },
                    detectFoldersFromPayloadAndFetchChildrenPlaylistsAndTracks
                )
            }
        }));
    };

    function cleanUpPlaylistsAndFolders(item) {
        if (item == null) return null;
        const type = item["item"]["data"]["__typename"];
        const isFolder = type == "Folder";

        const base = {
            "type": type,
            "data": {
                "id": item["item"]["data"]["uri"],
                "name": item["item"]["data"]["name"],
                "added_at": item["addedAt"]["isoString"]

            }
        };

        if (isFolder) {
            base["data"]["entries"] = item["item"]["data"]["entries"]
        } else {
            base["data"]["tracks"] = item["item"]["data"]["tracks"]

            base["data"]["owner"] = {
                "id": item["item"]["data"]["ownerV2"]["data"]["id"],
                "display_name": item["item"]["data"]["ownerV2"]["data"]["name"],
                "email": null,
                "images": item["item"]["data"]["ownerV2"]["data"]["avatar"] ? item["item"]["data"]["ownerV2"]["data"]["avatar"]["sources"] : [],
            }
            base["data"]["images"] = item["item"]["data"]["images"]["items"].filter(e => e).map(e => e["sources"]).flat(Infinity);
        }
        return base;
    }

    function cleanUpTracks(item) {
        if (item == null) return null;
        if (item["itemV2"]["data"]["__typename"] == "RestrictedContent") return null;

        return {
            "id": item["itemV2"]["data"]["uri"],
            "name": item["itemV2"]["data"]["name"],
            "duration_ms": item["itemV2"]["data"]["trackDuration"]["totalMilliseconds"],
            "explicit": item["itemV2"]["data"]["contentRating"]["label"] == "EXPLICIT",
            "artists": item["itemV2"]["data"]["artists"]["items"].map((artist) => artist.profile?.name),
            "added_at": item["addedAt"]["isoString"],
            "album": !item["itemV2"]["data"]["albumOfTrack"]["date"] || !item["itemV2"]["data"]["albumOfTrack"]["name"] ? null : {
                "id": item["itemV2"]["data"]["albumOfTrack"]["uri"],
                "name": item["itemV2"]["data"]["albumOfTrack"]["name"],
                "added_at": item["itemV2"]["data"]["albumOfTrack"]["date"]["isoString"],
                "images": item["itemV2"]["data"]["albumOfTrack"]["coverArt"]["sources"]
            },
        }
    }

})();