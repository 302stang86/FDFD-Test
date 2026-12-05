extends VBoxContainer

signal account_changed(account_email: String)
signal match_ready(host: bool, opponent_skin: int, layout: Dictionary, arena_id: int, coop: bool, difficulty: int, rule: int)
signal community_result(result: Dictionary)
signal connection_lost(message: String)
signal room_changed(in_room: bool)

const ROSTER := preload("res://character_roster.gd")
const BOT_MODEL := preload("res://bot_model.gd")

const BROWSER_CLIENT := """

(() => {
  if (window.fieldDayRooms) return;
  // Only a dedicated test Firebase project may be connected here.
  const sdk = Promise.resolve().then(async () => {
    const encoded = document.querySelector('meta[name="field-day-test-firebase"]')?.content;
    if (!encoded) throw new Error('Test online services are not configured. Solo play remains available.');
    const config = JSON.parse(atob(encoded));
    if (!/^fdfd-test(?:-[a-z0-9]+)?$/.test(config.projectId) || config.authDomain !== config.projectId + '.firebaseapp.com' || !config.apiKey || !config.appId) {
      throw new Error('Only a dedicated FDFD test Firebase project is permitted.');
    }
    const base = 'https://www.gstatic.com/firebasejs/11.10.0/firebase-';
    const [appSDK, a, f] = await Promise.all(['app', 'auth', 'firestore'].map(name => import(base + name + '.js')));
    const app = appSDK.initializeApp(config, 'field-day-test');
    return { a, f, auth: a.getAuth(app), db: f.getFirestore(app) };
  });
  sdk.catch(() => {});
  const state = { busy: false, status: 'Sign in to create or join a room.', email: '', code: '', mode: '', phase: '', guest: false, host: false, mine: 0, other: -1, ready: false, otherReady: false, connected: false };
  let active = null;
  let unsubscribe = null;
  let expiryTimer = null;
  let stopPeer = null;
  let connectTimer = null;
  let generation = 0;
  let pc = null, channel = null, peer = null, signaling = false;
  let pose = null, shots = [], won = false, peerLoaded = false, arenaConditions = null, coopState = null, botShots = [], objectiveState = null;
  let drops = [], pickups = [], pitch = 0;
  const timed = (task, message, ms = 10000) => {
    let timer;
    return Promise.race([task, new Promise((_, reject) => {
      timer = setTimeout(() => reject(new Error(message)), ms);
    })]).finally(() => clearTimeout(timer));
  };

  let mapResult = null, mapBusy = false, catalogCursor = null;
  const validMapRef = ref => ref && typeof ref.id === 'string' && /^[a-f0-9]{64}$/.test(ref.id)
    && typeof ref.version === 'string' && /^[a-f0-9]{32}$/.test(ref.version);

  async function loadMap(f, db, ref) {
    if (!validMapRef(ref)) throw new Error('Invalid published map reference.');
    const version = await timed(f.getDocFromServer(f.doc(db, 'fdfdMaps', ref.id, 'versions', ref.version)), 'Map load timed out.');
    if (!version.exists()) throw new Error('This published map version is unavailable.');
    const {title, layout} = version.data();
    if (typeof title !== 'string' || typeof layout !== 'string' || layout.length > 160000) throw new Error('Invalid published map.');
    const parsed = JSON.parse(layout);
    if (!parsed || parsed.version !== 2 || !Array.isArray(parsed.objects)) throw new Error('Invalid published map layout.');
    return {id: ref.id, version: ref.version, title, layout: parsed};
  }

  async function community(action, input) {
    if (mapBusy) return;
    mapBusy = true;
    try {
      const { f, auth, db } = await timed(sdk, 'Could not load Firebase.');
      const args = JSON.parse(input);
      if (action === 'list' || action === 'more') {
        if (action === 'list') catalogCursor = null;
        const constraints = [f.orderBy('publishedAt', 'desc'), f.limit(40)];
        if (catalogCursor) constraints.push(f.startAfter(catalogCursor));
        const page = await timed(f.getDocsFromServer(f.query(f.collection(db, 'fdfdMaps'), ...constraints)), 'Map directory timed out.');
        catalogCursor = page.docs.at(-1) || catalogCursor;
        mapResult = {action, more: page.size === 40, entries: page.docs.map(doc => {
          const {title, version} = doc.data();
          return {id: doc.id, title, version};
        }).filter(entry => validMapRef(entry) && typeof entry.title === 'string')};
      } else if (action === 'load') {
        mapResult = {action, entry: await loadMap(f, db, args)};
      } else if (action === 'publish') {
        const owner = auth.currentUser?.uid;
        if (!owner) throw new Error('Sign in to publish.');
        const title = args.title.trim(), layout = JSON.stringify(args.layout);
        if (!title || title.length > 40 || new TextEncoder().encode(layout).length > 160000) throw new Error('Map name or layout exceeds the publishing limit.');
        const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(owner + '\\n' + title));
        const id = Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('');
        const version = crypto.randomUUID().replaceAll('-', '');
        const catalog = f.doc(db, 'fdfdMaps', id);
        const batch = f.writeBatch(db);
        batch.set(catalog, {owner, title, version, publishedAt: f.serverTimestamp()});
        batch.set(f.doc(catalog, 'versions', version), {title, layout});
        await timed(batch.commit(), 'Firebase did not confirm publication.');
        mapResult = {action, entry: {id, version, title, layout: args.layout}};
      }
    } catch (error) {
      mapResult = {action, error: error.code === 'permission-denied' ? 'Community Maps permission denied. Check the Firebase map rules.' : (error.message || 'Community Maps request failed.')};
    } finally {
      mapBusy = false;
    }
  }

  function watch(f, db, room, code, uid, host, session, skin, map = null, arena = 1, mode = "duel", difficulty = 1, rule = 0) {
    const own = f.doc(room, 'signals', session, 'seats', host ? 'host' : 'guest');
    const remote = f.doc(room, 'signals', session, 'seats', host ? 'guest' : 'host');
    const seat = { f, room, uid, host, own, map, loadingMap: false, mapReady: host, local: { skin, ready: false } };
    if (host) Object.assign(seat.local, {arena, difficulty, rule});
    state.difficulty = difficulty;
    state.rule = rule;
    state.arena = arena;
    if (host && map) seat.local.map = {id: map.id, version: map.version};
    state.mapReady = host;
    state.mapTitle = map?.title || ['Field Day Arena', 'Open Field', 'Urban Perimeter'][arena];
    active = seat;
    Object.assign(state, { code, host, mine: skin, mode, phase: 'waiting', status: host ? 'Waiting for player 2.' : 'Joining lobby…' });
    unsubscribe = f.onSnapshot(room, snapshot => {
      if (active !== seat) return;
      if (!snapshot.exists()) { reset('Room unavailable.'); return; }
      const data = snapshot.data();
      if ((host ? data.hostUid : data.guestUid) !== uid || data.session !== session ||
          data.phase === 'closed' || data.expiresAt.toMillis() <= Date.now()) {
        reset('Room closed or expired.'); return;
      }
      clearTimeout(expiryTimer);
      expiryTimer = setTimeout(() => reset('Room expired.'), Math.max(0, data.expiresAt.toMillis() - Date.now()));
      state.phase = data.phase;
      state.guest = Boolean(data.guestUid);
      if (!state.ready) state.status = state.guest ? 'Both players must press Go.' : 'Waiting for player 2.';
    }, () => { if (active === seat) reset('Could not read the room. It may have expired.'); });
    stopPeer = f.onSnapshot(remote, snapshot => {
      if (!snapshot.exists() || active !== seat) return;
      let update;
      try { update = JSON.parse(snapshot.data().description); } catch { return; }
      if (!update || typeof update !== 'object') return;
      peer = update;
      if (peer.left) { reset('The other player left the room.'); return; }
      if (!Number.isInteger(peer.skin) || peer.skin < 0 || peer.skin > 12) return;
      state.other = peer.skin;
      state.otherReady = peer.ready === true;
      if (!seat.host && !seat.mapReady && !seat.loadingMap) {
        state.difficulty = [0, 1, 2].includes(update.difficulty) ? update.difficulty : 1;
        state.rule = [0, 2, 3].includes(update.rule) ? update.rule : 0;
        if (update.map == null) {
          const arena = update.arena;
          state.arena = Number.isInteger(arena) && arena >= 0 && arena <= 2 ? arena : 1;
          state.mapTitle = ['Field Day Arena', 'Open Field', 'Urban Perimeter'][state.arena];
          seat.mapReady = state.mapReady = true;
        } else {
          seat.loadingMap = true;
          state.status = 'Loading the host’s published map…';
          loadMap(f, db, update.map).then(map => {
            if (active !== seat) return;
            seat.map = map;
            state.mapTitle = map.title;
            seat.mapReady = state.mapReady = true;
            connectIfReady();
          }).catch(error => { if (active === seat) reset(error.message); });
        }
      }
      connectIfReady();
    }, () => { if (active === seat) reset('Could not read the other player. Check the Firebase room rules.'); });
    return publish(seat);
  }

  function publish(seat) {
    return timed(seat.f.setDoc(seat.own, {
      description: JSON.stringify(seat.local), updatedAt: seat.f.serverTimestamp()
    }), 'Firebase did not confirm the lobby update.');
  }

  function reset(status) {
    generation++;
    clearTimeout(expiryTimer);
    clearTimeout(connectTimer);
    if (unsubscribe) unsubscribe();
    if (stopPeer) stopPeer();
    unsubscribe = stopPeer = null;
    active = peer = null;
    if (pc) pc.close();
    pc = channel = null;
    signaling = false;
    pose = null; shots = []; won = false; peerLoaded = false; arenaConditions = null; coopState = null; botShots = []; objectiveState = null;
    drops = []; pickups = []; pitch = 0;
    Object.assign(state, { code: '', mode: '', phase: '', guest: false, ready: false, otherReady: false, other: -1, connected: false, status });
  }

  function acceptChannel(link, seat) {
    channel = link;
    let opened = false;
    link.onopen = async () => {
      if (opened || channel !== link || active !== seat) return;
      opened = true;
      clearTimeout(connectTimer);
      if (seat.host) {
        try {
          await timed(seat.f.updateDoc(seat.room, { phase: 'playing' }), 'Firebase did not confirm the match start.');
        } catch (error) {
          if (active === seat) reset(error.message);
          return;
        }
      }
      if (active !== seat || channel !== link || link.readyState !== 'open') return;
      state.connected = true;
      state.status = 'Match connected.';
    };
    link.onclose = () => { if (channel === link && active === seat) reset('The other player disconnected.'); };
    link.onmessage = ({ data }) => {
      if (channel !== link || typeof data !== 'string' || data.length > 1024) return;
      let message;
      try { message = JSON.parse(data); } catch { return; }
      if (!message || typeof message !== "object") return;
      if (Array.isArray(message.p) && message.p.length === 6 && message.p.every(Number.isFinite)) {
        pose = message.p;
        if (Number.isFinite(message.q) && Math.abs(message.q) <= 1.45) pitch = message.q;
      }
      if (!seat.host && Array.isArray(message.d) && message.d.length === 5 && drops.length < 24 &&
          message.d.every(Number.isFinite) && Number.isSafeInteger(message.d[0]) && message.d[0] > 0 &&
          Number.isInteger(message.d[1]) && message.d[1] >= 0 && message.d[1] <= 12) drops.push(message.d);
      if (Array.isArray(message.g) && message.g.length === 2 && pickups.length < 24 &&
          Number.isSafeInteger(message.g[0]) && message.g[0] > 0 && [0, 1].includes(message.g[1])) pickups.push(message.g);
      if (!seat.host && Array.isArray(message.o) && message.o.length === 5 && message.o.every(Number.isFinite)) objectiveState = message.o;
      if (Array.isArray(message.s) && message.s.length === 7 && message.s.every(Number.isFinite) && shots.length < 24) shots.push(message.s);
      if (!seat.host && state.mode === 'coop') {
        if (Array.isArray(message.c) && message.c.length === 7 &&
            Array.isArray(message.c[0]) && message.c[0].length === 2 &&
            message.c[0].every(bot => Array.isArray(bot) && (bot.length === 0 || (bot.length === 7 && bot.every(Number.isFinite)))) &&
            message.c.slice(1).every(Number.isSafeInteger) && [-1, 0, 1].includes(message.c[3]) &&
            message.c[4] >= 1 && message.c[4] <= 5 &&
            message.c.slice(5).every(score => score >= 0 && score <= 3)) coopState = message.c;
        if (Array.isArray(message.b) && message.b.length === 8 && message.b.every(Number.isFinite) && botShots.length < 24) botShots.push(message.b);
      }
      if (message.w === true) won = true;
      if (message.l === true) peerLoaded = true;
      if (!seat.host && !arenaConditions && Array.isArray(message.a) && message.a.length === 2 &&
          message.a.every(value => Number.isInteger(value) && value >= 0 && value <= 2)) arenaConditions = message.a;
    };
    if (link.readyState === "open") link.onopen();
  }

  async function connectIfReady() {
    const seat = active;
    if (!seat || !seat.mapReady || !state.ready || !state.otherReady) return;
    if (seat.host && pc && peer.sdp?.type === 'answer' && !pc.remoteDescription) {
      const connection = pc;
      if (connection.signalingState !== 'have-local-offer' || connection.applyingAnswer) return;
      connection.applyingAnswer = true;
      try { await connection.setRemoteDescription(peer.sdp); }
      catch { if (active === seat) reset('Could not connect to player 2.'); }
      return;
    }
    if (signaling || (!seat.host && peer.sdp?.type !== 'offer')) return;
    signaling = true;
    state.status = 'Both ready. Connecting players…';
    connectTimer = setTimeout(() => {
      if (active === seat && !state.connected) reset('Could not connect the players. Try another network or create a new room.');
    }, 30000);
    const attempt = generation;
    try {
      pc = new RTCPeerConnection({ iceServers: [{ urls: 'stun:stun.l.google.com:19302' }] });
      const connection = pc;
      if (seat.host) acceptChannel(connection.createDataChannel('field-day'), seat);
      else {
        connection.ondatachannel = ({ channel: incoming }) => {
          if (active === seat && pc === connection) acceptChannel(incoming, seat);
        };
        await connection.setRemoteDescription(peer.sdp);
      }
      await connection.setLocalDescription(seat.host ? await connection.createOffer() : await connection.createAnswer());
      if (connection.iceGatheringState !== 'complete') {
        await new Promise(resolve => {
          const done = () => {
            clearTimeout(timer);
            connection.removeEventListener('icegatheringstatechange', change);
            resolve();
          };
          const change = () => { if (connection.iceGatheringState === 'complete') done(); };
          const timer = setTimeout(done, 5000);
          connection.addEventListener('icegatheringstatechange', change);
        });
      }
      if (generation !== attempt) return;
      seat.local.sdp = connection.localDescription.toJSON();
      await publish(seat);
    } catch (error) {
      if (generation === attempt) reset('Could not start the player connection. Create a new room and retry.');
    }
  }

  function roomCode() {
    const values = new Uint32Array(1);
    do crypto.getRandomValues(values); while (values[0] >= 4294000000);
    return String(values[0] % 1000000).padStart(6, '0');
  }

  window.fieldDayRooms = {
    read() { return JSON.stringify(state); },
    community,
    takeMapResult() { const result = mapResult; mapResult = null; return JSON.stringify(result); },
    matchLayout() { return JSON.stringify(active?.map?.layout || {}); },
    take() {
      const packet = JSON.stringify({ p: pose, s: shots, w: won, l: peerLoaded, a: arenaConditions, q: pitch, d: drops, g: pickups, c: coopState, b: botShots, o: objectiveState });
      shots = []; won = false; drops = []; pickups = []; botShots = [];
      return packet;
    },
    send(raw) {
      if (!state.connected || channel?.readyState !== 'open' || channel.bufferedAmount > 64000) return;
      try { channel.send(raw); } catch {}
    },
    async publishOperative(slot, glb) {
      const endpoint = document.querySelector('meta[name="field-day-roster-publisher"]')?.content;
      if (!endpoint) throw new Error('Shared roster publishing is awaiting setup.');
      const { auth } = await timed(sdk, 'Could not load Firebase.');
      if (!auth.currentUser) throw new Error('Sign in with the verified roster publisher account.');
      const token = await auth.currentUser.getIdToken(true);
      const compressed = await new Response(
        new Blob([glb]).stream().pipeThrough(new CompressionStream('gzip'))
      ).blob();
      if (compressed.size > 12 * 1024 * 1024) throw new Error('The compressed character exceeds 12 MiB.');
      const response = await fetch(new URL('/roster/' + slot, endpoint), {
        method: 'POST', headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/gzip' },
        body: compressed, signal: AbortSignal.timeout(120000)
      });
      const result = await response.json();
      if (!response.ok) throw new Error(result.message);
      return result.message;
    },
    async run(action, first, second) {
      if (state.busy) return;
      state.busy = true;
      try {
        const { a, f, auth, db } = await timed(sdk, 'Could not load Firebase. Check your connection.');
        if (action === 'reset_password') {
          if (!first) throw new Error('Enter your email address to reset your password.');
          await timed(a.sendPasswordResetEmail(auth, first), 'Password reset request timed out.');
          state.status = 'If this email is registered, check your inbox and spam folder for a reset link.';
          return;
        }
        if (action === 'login' || action === 'register') {
          if (!first || !second) throw new Error('Enter an email and password.');
          const handler = action === 'login' ? a.signInWithEmailAndPassword : a.createUserWithEmailAndPassword;
          const result = await timed(handler(auth, first, second), 'Firebase sign-in timed out.');
          state.email = result.user.email;
          state.status = 'Signed in. Create or join a room.';
          return;
        }
        if (!auth.currentUser) throw new Error('Sign in first.');
        if (action === 'verify_publisher_email') {
          const user = auth.currentUser;
          if (user.email?.toLowerCase() !== 'mp1@firedefense.com') throw new Error('Sign in with the roster publisher account.');
          await timed(a.reload(user), 'Could not check your email verification status.');
          if (user.emailVerified) {
            state.status = 'Email verified. You can publish from the Character Editor.';
          } else {
            await timed(a.sendEmailVerification(user), 'Could not send the verification email.');
            state.status = 'Verification email sent. Check your inbox and spam folder, then open the link.';
          }
          return;
        }
        const uid = auth.currentUser.uid;
        if (action === 'leave' || action === 'logout') {
          const seat = active;
          if (seat?.host) await timed(f.updateDoc(seat.room, { phase: 'closed' }), 'Room close timed out.', 4000).catch(() => {});
          else if (seat) { seat.local.left = true; await publish(seat).catch(() => {}); }
          if (action === 'logout') {
            await a.signOut(auth);
            state.email = '';
          }
          reset(state.email ? 'Left room.' : 'Signed out.');
          return;
        }
        if (action === 'go') {
          if (!active || !state.guest || state.other < 0 || state.ready) return;
          const seat = active;
          seat.local.ready = true;
          try { await publish(seat); } catch (error) { seat.local.ready = false; throw error; }
          if (active !== seat) return;
          state.ready = true;
          state.status = 'Ready. Waiting for the other player.';
          connectIfReady();
          return;
        }
        if (active) throw new Error('Leave your current room first.');
        const skin = Number(second);
        if (!Number.isInteger(skin) || skin < 0 || skin > 12) throw new Error('Choose an operative first.');
        if (action === 'create') {
          const setup = JSON.parse(first);
          const arena = Number.isInteger(setup.arena) && setup.arena >= 0 && setup.arena <= 2 ? setup.arena : 1;
          const mode = setup.mode === 'coop' ? 'coop' : 'duel';
          const difficulty = [0, 1, 2].includes(setup.difficulty) ? setup.difficulty : 1;
          const rule = [0, 2, 3].includes(setup.rule) ? setup.rule : 0;
          const map = setup.map ? await loadMap(f, db, setup.map) : null;
          for (let attempt = 0; attempt < 2; attempt++) {
            const code = roomCode();
            const room = f.doc(db, 'fdfdRooms', code);
            try {
              const session = crypto.randomUUID().replaceAll('-', '');
              await timed(f.setDoc(room, {
                session,
                hostUid: uid, guestUid: null, mode, phase: 'waiting',
                createdAt: f.serverTimestamp(), expiresAt: f.Timestamp.fromMillis(Date.now() + 25 * 60000)
              }), 'Firebase did not confirm room creation.');
              await watch(f, db, room, code, uid, true, session, skin, map, arena, mode, difficulty, rule);
              return;
            } catch (error) {
              if (error.code !== 'permission-denied') throw error;
            }
          }
          throw new Error('Firebase refused room creation. Check that the FDFD Firestore rules are published.');
        }
        if (action === 'join') {
          if (!/^\\d{6}$/.test(first)) throw new Error('Enter a six-digit room code.');
          const room = f.doc(db, 'fdfdRooms', first);
          try {
            await timed(f.updateDoc(room, { guestUid: uid }), 'Firebase did not confirm the room join.');
          } catch (error) {
            if (!['permission-denied', 'not-found'].includes(error.code)) throw error;
          }
          const joined = await timed(f.getDocFromServer(room), 'Could not confirm the lobby.').catch(() => null);
          if (!joined?.exists() || joined.data().guestUid !== uid || joined.data().phase !== 'waiting' || !['duel', 'coop'].includes(joined.data().mode)) {
            throw new Error('Duel room unavailable. Check the code, use a second account, or ask the host for a new room.');
          }
          await watch(f, db, room, first, uid, false, joined.data().session, skin, null, 1, joined.data().mode);
        }
      } catch (error) {
        const messages = {
          'auth/invalid-credential': 'Email or password is incorrect.',
          'auth/user-disabled': 'This account is disabled. Contact the game administrator.',
          'auth/too-many-requests': 'Too many attempts. Wait before trying again or reset your password.',
          'auth/invalid-email': 'Enter a valid email address.',
          'auth/email-already-in-use': 'This email is registered. Use Sign in.',
          'auth/weak-password': 'Use at least six characters for the password.',
          'auth/operation-not-allowed': 'Email sign-in is disabled in Firebase.',
          'auth/network-request-failed': 'Could not reach Firebase.'
        };
        const status = messages[error.code] || error.message || 'Multiplayer request failed.';
        if (active && (action === 'create' || action === 'join')) reset(status);
        else state.status = status;
      } finally {
        state.busy = false;
      }
    }
  };

  sdk.then(({ a, auth }) => a.onAuthStateChanged(auth, user => {
    state.email = user?.email || '';
    if (!state.busy && !active) state.status = user ? 'Signed in. Create or join a room.' : 'Sign in to create or join a room.';
  })).catch(() => { state.status = 'Test online services are not configured. Solo play remains available.'; });
})();
"""

var email: LineEdit
var password: LineEdit
var code: LineEdit
var seats: HBoxContainer
var local_player: Dictionary
var other_player: Dictionary
var go: Button
var selected_skin: Callable
var in_room := false
var match_started := false
var status: Label
var sign_in: Button
var register: Button
var reset_password: Button
var sign_out: Button
var verify_publisher_email: Button
var create_room: Button
var join_room: Button
var leave: Button
var poll_left := 0.0
var account_email := ""
var community_map_options := Callable()
var room_arena: OptionButton
var room_mode: OptionButton
var bot_difficulty: OptionButton
var room_rule: OptionButton
const RULE_VALUES := [0, 2, 3]
const RULE_NAMES := ["Standard", "Capture the Flag", "King of the Hill"]
var room_map_refs: Array[Dictionary] = []

func _ready() -> void:
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	if not OS.has_feature("web"):
		status.text = "Online rooms are available in the web build."
		set_process(false)
		return
	JavaScriptBridge.eval(BROWSER_CLIENT, true)
	email = field("Email")
	email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	password = field("Password")
	password.secret = true
	password.text_submitted.connect(func(_text: String): sign_in_or_register("login"))
	sign_in = button("Sign in", sign_in_or_register.bind("login"))
	register = button("Register", sign_in_or_register.bind("register"))
	reset_password = button("Reset password", func(): request_room("reset_password", email.text.strip_edges(), ""))
	move_child(status, reset_password.get_index())
	verify_publisher_email = button("Verify publisher email", request_room.bind("verify_publisher_email", "", ""))
	sign_out = button("Sign out", request_room.bind("logout", "", ""))
	room_mode = OptionButton.new()
	room_mode.add_item("1v1 Duel")
	room_mode.add_item("2 Players vs. 2 Bots · Best of 5")
	room_mode.item_selected.connect(func(_index: int): update_room_ui())
	add_child(room_mode)
	bot_difficulty = OptionButton.new()
	for label in ["Bots: Easy", "Bots: Normal", "Bots: Hard"]:
		bot_difficulty.add_item(label)
	bot_difficulty.select(1)
	add_child(bot_difficulty)
	room_rule = OptionButton.new()
	for label in RULE_NAMES:
		room_rule.add_item("Rules: " + label)
	room_rule.tooltip_text = "Capture the Flag and King of the Hill end a round when a team holds the flag zone for 60 seconds."
	add_child(room_rule)
	room_arena = OptionButton.new()
	room_arena.tooltip_text = "Map for the room you host"
	room_arena.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	room_arena.get_popup().about_to_popup.connect(refresh_room_maps)
	add_child(room_arena)
	refresh_room_maps()
	create_room = button("Create Room", create_selected_room)
	code = field("Six-digit room code")
	code.max_length = 6
	code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	join_room = button("Join Room", join_entered_room)
	seats = HBoxContainer.new()
	seats.add_theme_constant_override("separation", 8)
	add_child(seats)
	local_player = build_seat()
	other_player = build_seat()
	go = button("Go", request_room.bind("go", "", ""))
	leave = button("Leave Room", request_room.bind("leave", "", ""))
	update_room_ui()

func build_seat() -> Dictionary:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 116
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seats.add_child(column)
	var portrait := SubViewportContainer.new()
	portrait.custom_minimum_size.y = 98
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.stretch = true
	column.add_child(portrait)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	portrait.add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.85
	camera.position = Vector3(0.0, 0.8, 3.0)
	viewport.add_child(camera)
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-30, 15, 0)
	light.light_energy = 1.25
	viewport.add_child(light)
	var model := Node3D.new()
	viewport.add_child(model)
	var caption := Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(caption)
	return {"caption": caption, "viewport": viewport, "model": model, "skin": -2}

func update_seat(seat: Dictionary, skin: int, title: String, detail: String) -> void:
	seat.caption.text = title + "\n" + detail
	if seat.skin == skin:
		return
	seat.skin = skin
	for child in seat.model.get_children():
		seat.model.remove_child(child)
		child.queue_free()
	if skin >= 0:
		var operative := BOT_MODEL.new()
		seat.model.add_child(operative)
		operative.setup(skin, false)
	seat.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func field(placeholder: String) -> LineEdit:
	var entry := LineEdit.new()
	entry.placeholder_text = placeholder
	add_child(entry)
	return entry

func button(title: String, callback: Callable) -> Button:
	var control := Button.new()
	control.text = title
	control.pressed.connect(callback)
	add_child(control)
	return control

func sign_in_or_register(action: String) -> void:
	if not sign_in.disabled:
		request_room(action, email.text.strip_edges(), password.text)

func refresh_room_maps() -> void:
	var previous: Dictionary = room_map_refs[room_arena.selected] if room_arena.selected >= 0 else {"arena": 1}
	room_arena.clear()
	room_map_refs.clear()
	for title in ["Field Day Arena", "Open Field", "Urban Perimeter"]:
		room_map_refs.append({"arena": room_arena.item_count})
		room_arena.add_item(title)
	if community_map_options.is_valid():
		for entry in community_map_options.call():
			room_map_refs.append({"arena": 1, "map": {"id": entry.id, "version": entry.version}})
			room_arena.add_item(String(entry.title))
	var index := room_map_refs.find(previous)
	room_arena.select(index if index >= 0 else 1)

func create_selected_room() -> void:
	var setup := room_map_refs[room_arena.selected].duplicate()
	setup["mode"] = "coop" if room_mode.selected == 1 else "duel"
	setup["difficulty"] = bot_difficulty.selected
	setup["rule"] = RULE_VALUES[room_rule.selected]
	request_room("create", JSON.stringify(setup), str(selected_skin.call()))

func join_entered_room() -> void:
	request_room("join", code.text.strip_edges(), str(selected_skin.call()))

func request_room(action: String, first: String, second: String) -> void:
	var client = JavaScriptBridge.get_interface("fieldDayRooms")
	if client != null:
		client.run(action, first, second)
	update_room_ui()

func _process(delta: float) -> void:
	poll_left -= delta
	if poll_left <= 0.0:
		poll_left = 0.25
		update_room_ui()

func update_room_ui() -> void:
	var client = JavaScriptBridge.get_interface("fieldDayRooms")
	if client == null:
		status.text = "Could not initialize multiplayer in this browser."
		return
	var result = JSON.parse_string(str(client.takeMapResult()))
	if result is Dictionary:
		community_result.emit(result)
	var state = JSON.parse_string(str(client.read()))
	if not state is Dictionary:
		return
	var current_email := String(state.email)
	if current_email != account_email:
		if not current_email.is_empty():
			password.clear()
		account_email = current_email
		account_changed.emit(account_email)
	var signed_in := not account_email.is_empty()
	var room_open := not String(state.code).is_empty()
	var busy := bool(state.busy)
	seats.visible = signed_in and room_open
	status.text = "Contacting Firebase…" if busy else String(state.status)
	if room_open:
		status.text = "%s · Room %s · %d/2
%s" % ["2 Players vs. 2 Bots" if state.mode == "coop" else "1v1 Duel", state.code, 2 if state.guest else 1, String(state.get("mapTitle", "Open Field")) + rule_label(int(state.get("rule", 0))) + "\n" + status.text]
		var mine := int(state.mine)
		var other := int(state.other)
		update_seat(local_player, mine, "You · " + ROSTER.profile(mine)[0], "Ready" if state.ready else "Waiting")
		if other >= 0:
			update_seat(other_player, other, ("Teammate · " if state.mode == "coop" else "Opponent · ") + ROSTER.profile(other)[0], "Ready" if state.otherReady else "Waiting")
		else:
			update_seat(other_player, -1, "Opponent", "Loading operative…" if state.guest else "Waiting to join")
	else:
		local_player.skin = -2
		other_player.skin = -2
	for control in [email, password, sign_in, register, reset_password]:
		control.visible = not signed_in
	for control in [room_mode, room_rule, room_arena, create_room, code, join_room]:
		control.visible = signed_in and not room_open
	for control in [seats, go, leave]:
		control.visible = signed_in and room_open
	verify_publisher_email.visible = not room_open and account_email.to_lower() == "mp1@firedefense.com"
	sign_out.visible = signed_in and not room_open
	for control in [sign_in, register, reset_password, verify_publisher_email, sign_out, create_room, join_room, leave]:
		control.disabled = busy
	bot_difficulty.visible = signed_in and not room_open and room_mode.selected == 1
	bot_difficulty.disabled = busy
	room_mode.disabled = busy
	room_rule.disabled = busy
	room_arena.disabled = busy
	go.disabled = busy or not bool(state.get("mapReady", false)) or not state.guest or int(state.other) < 0 or state.ready
	go.text = "Ready" if state.ready else "Go"
	if room_open != in_room:
		in_room = room_open
		room_changed.emit(in_room)
	if match_started and not room_open:
		match_started = false
		connection_lost.emit(String(state.status))
	if not match_started and room_open and state.phase == "playing" and state.connected:
		match_started = true
		var layout = JSON.parse_string(str(client.matchLayout()))
		match_ready.emit(bool(state.host), int(state.other), layout if layout is Dictionary else {}, int(state.get("arena", 1)), state.mode == "coop", int(state.get("difficulty", 1)), int(state.get("rule", 0)))

func leave_match() -> void:
	if match_started:
		match_started = false
		request_room("leave", "", "")

func rule_label(rule: int) -> String:
	var index := RULE_VALUES.find(rule)
	return "" if index <= 0 else " · " + RULE_NAMES[index]
