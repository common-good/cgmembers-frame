<?php
namespace CG\Web;
use CG as r;
use CG\Db as db;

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
 *     body: {"ssid": "<value of the SSESS... cookie>"}
 *   200 {"uid": <int>, "agent": <int>, "name": "<bestName>", "sponsored": <bool>,
 *        "admin": <bool>, "manage": <bool>, "menu": [...]}
 *   (uid is the account being acted on, agent the signed-in user, manage whether the agent may change
 *   that account's settings, as for the Settings menu)
 *   401 no matching session, or bad/missing shared secret
 *   400 missing ssid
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

  $body = json_decode(file_get_contents('php://input'), TRUE);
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

  $menu = ['Dashboard', 'History', 'Community'];
  if ($a->co) $menu[] = 'Company';
  if ($isAdmin) $menu[] = 'Admin';
  $menu[] = 'Settings'; // always last

  return exitJson([
    'uid'       => (int) $a->id,
    'agent'     => $agent,
    'manage'    => (bool) $manage,
    'qid'       => $a->mainQid,
    'name'      => $a->bestName,
    'sponsored' => (bool) $a->sponsored,
    'admin'     => $isAdmin,
    'menu'      => $menu,
    'register'  => $register, // a cash register's session: it cannot change account, and ends when the register locks again
  ], X_OK);
}
