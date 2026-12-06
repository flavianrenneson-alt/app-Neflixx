import json, urllib.request, ssl, sys, time

ssl._create_default_https_context = ssl._create_unverified_context
HEADERS = {"User-Agent": "Mozilla/5.0", "Referer": "https://natistream.fr/", "Origin": "https://natistream.fr"}
BASE = "https://natistream.fr"
BAD_HOSTS = ["uqload", "mixdrop"]
errors = []
warnings = []
ok_count = 0

def fetch(url):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read())

def fetch_text(url):
    h = dict(HEADERS)
    h["Accept"] = "text/event-stream"
    req = urllib.request.Request(url, headers=h)
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8")

def parse_sse(text):
    sources, has_more, next_val = [], False, None
    for block in text.split("\n\n"):
        event, data = "", ""
        for line in block.split("\n"):
            if line.startswith("event:"): event = line[6:].strip()
            elif line.startswith("data:"): data += line[5:].strip()
        if event == "sources" and data:
            for s in json.loads(data):
                if s.get("url"): sources.append(s)
        elif event == "done" and data:
            d = json.loads(data)
            has_more, next_val = d.get("hasMore", False), d.get("next")
    return sources, has_more, next_val

def test_sources(title, tmdb_id, mtype, season=None, episode=None):
    global ok_count
    url = f"{BASE}/api/sources/stream?tmdbId={tmdb_id}&type={mtype}"
    if mtype == "tv" and season and episode:
        url += f"&season={season}&episode={episode}"
    try:
        text = fetch_text(url)
        sources, has_more, nxt = parse_sse(text)
        good = [s for s in sources if not any(h in s.get("url","").lower() for h in BAD_HOSTS)]
        bad = [s for s in sources if any(h in s.get("url","").lower() for h in BAD_HOSTS)]
        
        status = "OK" if good else ("WARN" if bad else "VIDE")
        sym = {"OK": "+", "WARN": "!", "VIDE": "X"}[status]
        
        print(f"  [{sym}] Sources: {len(good)} OK, {len(bad)} filtrees (uqload/mixdrop)")
        for s in good:
            host = s.get("host") or s.get("title") or "?"
            q = s.get("quality","?")
            lang = s.get("language","?")
            u = s.get("url","")[:70]
            playable = "HLS" if ".m3u8" in u else "MP4" if ".mp4" in u else "?"
            print(f"      {host:20s} {q:8s} {lang:6s} [{playable}] {u}...")
        
        if not good and bad:
            warnings.append(f"{title}: que des sources uqload/mixdrop ({len(bad)})")
        elif not good and not bad:
            warnings.append(f"{title}: aucune source")
        else:
            ok_count += 1
            # Test if URL is reachable
            test_url = good[0].get("url","")
            try:
                req = urllib.request.Request(test_url, method="HEAD", headers=HEADERS)
                with urllib.request.urlopen(req, timeout=10) as r:
                    ct = r.headers.get("Content-Type","?")
                    print(f"      -> URL accessible: {r.status} ({ct})")
            except Exception as e:
                print(f"      -> URL test: {e}")
                
    except Exception as e:
        errors.append(f"{title}: {e}")
        print(f"  [X] ERREUR: {e}")

print("=" * 60)
print("NATISTREAM APP - TEST COMPLET")
print("=" * 60)

# TEST 1: Trending
print("\n--- TEST 1: API Trending ---")
try:
    movies = fetch(f"{BASE}/api/tmdb/list/trending?type=movie")
    series = fetch(f"{BASE}/api/tmdb/list/trending?type=tv")
    print(f"  [+] Films trending: {len(movies.get('results',[]))}")
    print(f"  [+] Series trending: {len(series.get('results',[]))}")
except Exception as e:
    errors.append(f"Trending: {e}")
    print(f"  [X] ERREUR: {e}")

# TEST 2: Discover
print("\n--- TEST 2: API Discover ---")
try:
    action = fetch(f"{BASE}/api/tmdb/discover?type=movie&genre=28&page=1")
    anime = fetch(f"{BASE}/api/tmdb/discover?type=tv&genre=16&lang=ja&page=1")
    comedy = fetch(f"{BASE}/api/tmdb/discover?type=movie&genre=35&page=1")
    print(f"  [+] Action: {len(action.get('results',[]))}")
    print(f"  [+] Anime: {len(anime.get('results',[]))}")
    print(f"  [+] Comedie: {len(comedy.get('results',[]))}")
except Exception as e:
    errors.append(f"Discover: {e}")
    print(f"  [X] ERREUR: {e}")

# TEST 3: Search
print("\n--- TEST 3: API Recherche ---")
for q in ["batman", "one piece", "stranger things"]:
    try:
        data = fetch(f"{BASE}/api/tmdb/search?q={q}")
        items = data if isinstance(data, list) else data.get("results", [])
        print(f"  [+] '{q}': {len(items)} resultats")
        if not items:
            warnings.append(f"Recherche '{q}' vide")
    except Exception as e:
        errors.append(f"Search '{q}': {e}")
        print(f"  [X] '{q}': {e}")

# TEST 4: Sources - Films connus
print("\n--- TEST 4: Sources Films ---")
test_films = [
    ("Gladiator II", 558449, "movie"),
    ("Interstellar", 157336, "movie"),
    ("Oppenheimer", 872585, "movie"),
    ("Dune 2", 693134, "movie"),
]
for title, tid, t in test_films:
    print(f"\n  {title} (id={tid}):")
    test_sources(title, tid, t)

# TEST 5: Sources - Series
print("\n--- TEST 5: Sources Series ---")
test_series = [
    ("Stranger Things", 66732, "tv", 1, 1),
    ("One Piece", 37854, "tv", 1, 1),
    ("Breaking Bad", 1396, "tv", 1, 1),
]
for title, tid, t, s, e in test_series:
    print(f"\n  {title} S{s}E{e} (id={tid}):")
    test_sources(title, tid, t, s, e)

# TEST 6: Similar
print("\n--- TEST 6: API Similaires ---")
try:
    sim = fetch(f"{BASE}/api/tmdb/similar/movie/558449")
    items = sim if isinstance(sim, list) else sim.get("results", [])
    print(f"  [+] Similaires Gladiator II: {len(items)}")
except Exception as e:
    errors.append(f"Similar: {e}")
    print(f"  [X] ERREUR: {e}")

# RESUME
print("\n" + "=" * 60)
print("RESUME")
print("=" * 60)
print(f"  Sources OK: {ok_count}/{len(test_films)+len(test_series)}")
print(f"  Erreurs: {len(errors)}")
print(f"  Warnings: {len(warnings)}")
if errors:
    print("\n  ERREURS:")
    for e in errors: print(f"    - {e}")
if warnings:
    print("\n  WARNINGS:")
    for w in warnings: print(f"    - {w}")
print()
