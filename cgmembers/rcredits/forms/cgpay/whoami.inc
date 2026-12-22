<?php
namespace CG\Web;
use CG as r;
use CG\Db as db;
use CG\Backend as be;

/**
 * @file
 * Server-to-server "who is this session" endpoint for the SvelteKit cgpay POC.
 *
 * The cgpay POC's +layout.server.ts calls this on every SSR render so PHP stays
 * the single source of truth for identity. When the user switches accounts on
 * the PHP side (or signs out), the very next node navigation sees the change.
 *
 * Flow:
 *   POC POST /cgpay/whoami
 *     X-CG-Internal-Token: <shared secret>
 *     body: {"ssid": "<value of the SSESS... cookie>", "messages": <bool>}
 *   200 {"uid": <int>, "agent": <int>, "name": "<bestName>", "sponsored": <bool>,
 *        "admin": <bool>, "manage": <bool>, "menu": [...], "accounts": [{"qid", "name"}, ...], "search": <bool>,
 *        "messages": [{"type", "text"}, ...]}
 *   (uid is the account being acted on, agent the signed-in user, manage whether the agent may change
 *   that account's settings, as for the Settings menu; accounts are the ones the agent may switch to, as in
 *   the member site's account selector, the agent's own first; search: an admin who switches by typing an
 *   account instead, so accounts is empty; a cash register's session gets neither)
 *   401 no matching session, or bad/missing shared secret
 *   400 missing ssid
 *
 * messages (only when asked for) are the ones PHP said (say()) and has not shown yet, as plain
 * text; they leave the session here, so node shows each once (eg after a go('dashboard', $msg)).
 *
 * Shared secret is CGPAY_SSO_SECRET (config.json `cgpaySsoSecret`); same key as
 * /cgpay/sso and /cgpay/lookup. Fails closed when either side has an empty value.
 */
function cgpayWhoami() {
  if (nni($_SERVER, 'REQUEST_METHOD') !== 'POST') return exitJust(X_SYNTAX);

  $expected = CGPAY_SSO_SECRET;
  $provided = nni($_SERVER, 'HTTP_X_CG_INTERNAL_TOKEN');
  if (empty($expected) || empty($provided) || !hash_equals($expected, $provided)) {
    return exitJust(X_UNAUTH);
  }

  $body = json_decode(test() ? nni($GLOBALS, 'testBody') : file_get_contents('php://input'), TRUE);
  $ssid = isset($body['ssid']) ? trim((string) $body['ssid']) : '';
  if ($ssid === '') return exitJust(X_SYNTAX);

  // sessions.uid is the agent (signed-in user). The active account the user is
  // currently acting on lives in sessions.acct - Acct::setAcct writes it on
  // every account switch (`db\update('sessions', ray('uid acct ssid', ...), 'ssid')`
  // in acct.class). Prefer that so node reflects account switches made on PHP.
  // Fall back to uid when acct hasn't been written yet (fresh session).
  $row = db\row('sessions', 'ssid=:sid', ['sid' => $ssid]);
  if (!$row) return exitJust(X_UNAUTH);
  $register = FALSE;
  if ($row->appToken) { // opened from the store app: it lasts only while the app's token allows it (see appGate())
    require_once __DIR__ . '/token.inc';
    if (!$t = appSessionRow($row->appToken)) {db\del('sessions', 'ssid', $ssid); return exitJust(X_UNAUTH);}
    $register = (bool) $t->lockedTo;
  }
  $uid = (int) ($row->acct ?? 0) ?: (int) ($row->uid ?? 0);
  if (!$uid) return exitJust(X_UNAUTH);

  $a = r\acct($uid);
  if (!$a) return exitJust(X_UNAUTH);

  $isAdmin = (bool) $a->can(B_ADMIN);
  $agent = (int) ($row->uid ?? 0) ?: $uid;
  $am = $agent == $uid ? $a : r\acct($uid, $agent);
  $manage = $am && $am->can(B_MANAGE) && !$am->depends && !$am->closed;

  $menu = cgpayMenu($a);

  $search = !$register && $am && $am->admSeeAccts;
  $accounts = [];
  if (!$register && !$search && $am) foreach (be\accountChoices($am) ?: [] as $k => $nm) {
    if ($b = r\acct($k)) $accounts[] = ['qid' => $b->mainQid, 'name' => $nm];
  }

  return exitJson([
    'uid'       => (int) $a->id,
    'agent'     => $agent,
    'manage'    => (bool) $manage,
    'qid'       => $a->mainQid,
    'name'      => $a->bestName,
    'sponsored' => (bool) $a->sponsored,
    'admin'     => $isAdmin,
    'menu'      => $menu,
    'accounts'  => $accounts,
    'search'    => $search,
    'register'  => $register, // a cash register's session: it cannot change account, and ends when the register locks again
    'messages'  => empty($body['messages']) ? [] : takeMessages($ssid, (string) $row->session),
  ], X_OK);
}

/**
 * Take the messages waiting in session $ssid, whose data is $s, as [[type, text], ...] in plain text.
 * The session keeps them if its data does not decode exactly, or if PHP rewrote it meanwhile (they show next time).
 */
function takeMessages($ssid, $s) {
  if (!$data = sessionData($s) or !$msgs = nni($data, 'messages')) return [];
  unset($data['messages']);
  $q = db\q('UPDATE sessions SET session=:new WHERE ssid=:ssid AND session=:s', ['new' => sessionBlob($data)] + compact('ssid', 's'));
  if (!$q or !$q->rowCount()) return [];
  $plain = function ($text) {return trim(html_entity_decode(strip_tags(preg_replace('~<br\s*/?>|</p>~i', "\n", $text)), ENT_QUOTES | ENT_HTML5, 'UTF-8'));};
  foreach ($msgs as $type => $texts) foreach ($texts as $text) $res[] = ['type' => $type, 'text' => $plain($text)];
  return $res ?? [];
}

/**
 * Return session data stored in PHP's own session format ("key|serialized value" for each key), or NULL if it is not exactly that.
 * session_decode() does not do here, because it needs this to be the active session.
 */
function sessionData($s) {
  for ($data = [], $i = 0; $i < strlen($s); $i = $j + strlen(serialize($v))) {
    if (!$j = strpos($s, '|', $i)) return NULL;
    $k = substr($s, $i, $j++ - $i);
    $v = @unserialize(substr($s, $j), ['allowed_classes' => FALSE]); // trailing data (the next keys) is ignored
    if ($v === FALSE and substr($s, $j, 4) != 'b:0;') return NULL;
    $data[$k] = $v;
  }
  return sessionBlob($data) === $s ? $data : NULL;
}

function sessionBlob($data) {return join('', array_map(fn($k, $v) => "$k|" . serialize($v), array_keys($data), $data));}

/**
 * The website's menu for account $a: Dashboard, History, Community, Company (a company), Admin (an admin) and Settings, always last.
 * The store app gets it too (see cgpayBankInfo), to show the same menu offline.
 */
function cgpayMenu($a) {return array_merge(['Dashboard', 'History', 'Community'], $a->co ? ['Company'] : [], $a->can(B_ADMIN) ? ['Admin'] : [], ['Settings']);}
