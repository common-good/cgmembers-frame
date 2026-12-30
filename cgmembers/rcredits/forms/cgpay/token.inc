<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Db as db;
use CG\Util as u;

/**
 * @file
 * Shared code of the store app's token sign-in endpoints (/cgpay/signin, mfa, device, account, enter, lock, unlock, claim). Redeeming a one-time code and sign-out (revoke) are node's own, see web/src/lib/server/app-token.ts.
 *
 * The app signs in once and keeps a revocable token (only its sha256 is stored, in app_tokens). Every call
 * comes from the node server (X-CG-Internal-Token, like /cgpay/sso), never from the browser. Errors are JSON
 * {"error": "<code>"} so the app can word them itself.
 *
 * A token can be locked to a company the member manages (the app as a cash register, see /cgpay/lock): it then works for
 * that company only, and opens nothing else (no live pages, no other accounts) until a manager unlocks it for a while (/cgpay/unlock).
 */

const APP_TOKEN_DAYS = 90; // a token not used for this long stops working
const APP_CODE_SECS = 60; // life of a one-time code for opening a live page
const APP_MFA_SECS = 600; // life of the second sign-in step
const APP_UNLOCK_SECS = 120; // a manager's unlock of a locked token lasts this long without use
const APP_UNLOCK_MAX_SECS = 300; // and never longer than this after the unlock
const APP_API_VERSION = 40206; // the legacy app's version, so the device id has the current format

/**
 * Check the method and shared secret, then return the request fields, or FALSE after replying with the error.
 */
function appIn() {
  global $channel; $channel = TX_API;
  if (nni($_SERVER, 'REQUEST_METHOD') !== 'POST') {exitJust(X_SYNTAX); return FALSE;}
  $given = (string) nni($_SERVER, 'HTTP_X_CG_INTERNAL_TOKEN');
  if (CGPAY_SSO_SECRET === '' or !hash_equals(CGPAY_SSO_SECRET, $given)) {exitJust(X_UNAUTH); return FALSE;}
  $in = json_decode(test() ? nni($GLOBALS, 'testBody') : file_get_contents('php://input'), TRUE) ?: [];
  if (filter_var(nni($in, 'ip'), FILTER_VALIDATE_IP)) {
    $_SERVER['REMOTE_ADDR'] = $in['ip']; // the caller is the node server, so flood control must see the member's address, not its own
    \drupal_static_reset('ip_address'); // ip_address() may have cached the node server's address already
  }
  return $in;
}

/**
 * Reply with an error code (and the HTTP status that goes with it).
 */
function appErr($code, $status = X_NOTFOUND) {return exitJson(['error' => $code], $status);}

function appHash($s) {return hash('sha256', (string) $s);}

/**
 * Finish a sign-in: flood control, the password, the account checks, then a token or (with MFA) a handle for /cgpay/mfa.
 * @param string $password: the member's password, or NULL when a scanned card was enough (demo only, see /cgpay/card)
 * @param bool $skipMfa: no emailed passcode (demo only)
 * @param int $actFor: the account the app should act for first (a company card's company), or NULL
 */
function appVerify($uid, $password, $label, $deviceKey, $skipMfa = FALSE, $actFor = NULL) {
  $sta = [];
  if (w\flooding($uid, $sta, $err)) return appErr('flooding', X_TOOMANY);
  $a = r\acct($uid);
  if (!is_null($password)) {
    $success = ($a and $a->passwordOkay($password, 'pass', $err));
    w\updateFlood($sta, $success, $err);
    if (!$success) return appErr('bad-login', X_UNAUTH);
  }
  if (!$a->ok) return appErr('not-ok', X_FORBIDDEN);
  if (isPRODUCTION and $a->admin and !u\strongPass((string) $password, u\pwAvoid($a))) return appErr('weak-admin-password', X_FORBIDDEN);

  if ($skipMfa or !$a->canMfa or appTrusted($uid, $deviceKey)) return appIssue($uid, $label, $deviceKey, FALSE, $actFor);

  $nonce = u\randomString(8, 'digits') . '';
  r\rMail('confirm-signin', $uid, compact('nonce'));
  $expires = now() + APP_MFA_SECS;
  $uid .= '';
  return exitJson(['mfa' => u\cryRay(compact(ray('uid nonce expires label deviceKey actFor')))], X_OK);
}

/**
 * Return whether a scanned card may sign the account in to the store app: not an administrator's, since a card is easily copied (on demo
 * it is enough by itself). Except on a developer's own machine, where the app's tests switch to demo by the test administrator's card.
 */
function appCardOk($a) {global $testOnline; return (!$a->admin or (isLOCAL and !(test() and $testOnline)));}

/**
 * Return whether this server is demo. A developer's own machine can pretend to be (testops 'demo', and the feature tests), so the store app's env switching can be tested against one server; an online server never can.
 */
function appDemo() {global $testDemo; return (bool) (isDEMO or (test() and $testDemo) or (isLOCAL and !test() and getv('testDemo', 0)));}

/**
 * Return whether the token carries this server's tag. A developer's machine acting as demo also takes its own stage's tokens, since in the tests one server stands in for both envs.
 */
function appTagOk($token) {return u\starts($token, appEnv()) or (isLOCAL and !test() and appDemo() and u\starts($token, STAGE . '.'));}

/**
 * Return this server's tag for its tokens, so the app can tell which env a token is for and no env takes another's.
 * beta shares main's config (and database), so its tokens are main's.
 */
function appEnv() {return (appDemo() ? 'demo' : STAGE) . '.';} // a developer's machine acting as demo tags its tokens as demo's, as the app expects

/**
 * Make a token for the member, record it, and reply with it and the device credentials the transaction screens need.
 * @param bool $trust: this device skips MFA from now on
 * @param int $actFor: the account the app should act for first, or NULL
 * @param int $only: the one account the token reaches (a legacy device moved to the store app, see /cgpay/claim), or 0
 * @param assoc $more: more fields for the reply
 */
function appIssue($uid, $label, $deviceKey, $trust, $actFor = NULL, $only = 0, $more = []) {
  [$token] = appNewToken($uid, $label, $deviceKey, $trust, $only);
  $row = $only ? (object) ['onlyAcct' => $only, 'lockedTo' => NULL] : NULL;
  return exitJson(['token' => $token] + appMember($uid, $row) + ($actFor ? ['account' => (int) $actFor] : []) + $more, X_OK);
}

/**
 * Make a token for the member and record it (only its hash). Return [the token, its record ID].
 */
function appNewToken($uid, $label, $deviceKey, $trust, $only = 0) {
  $token = appEnv() . bin2hex(random_bytes(32));
  $created = $lastUsed = now();
  $expires = $created + APP_TOKEN_DAYS * DAY_SECS;
  $tokenHash = appHash($token);
  $deviceHash = $deviceKey ? appHash($deviceKey) : NULL;
  $trusted = $trust ? 1 : 0;
  $label = mb_substr(trim((string) $label), 0, 60);
  $onlyAcct = $only ?: NULL;
  $id = db\insert('app_tokens', compact(ray('uid tokenHash deviceHash label trusted created lastUsed expires onlyAcct')));
  return [$token, (int) $id];
}

/**
 * Return what the app keeps about the member: uid, name (a locked cash register names whose password unlocks it), whether they switch accounts by typing (admins), the accounts they may act for
 * (companies only if they manage them), and lockedTo (the company a locked token works for, or 0). A locked token gets just that company (see appOnly()).
 */
function appMember($uid, $row = NULL) {
  $accounts = [];
  $locked = appLocked($row);
  if ($only = appOnly($row)) {
    if ($one = appAccount($only, $uid)) $accounts[] = $one;
  } else foreach (be\accountChoices(r\acct($uid), B_BUY, 'u.:IS_OK', TRUE) ?: [] as $id => $name) {
    if ((!r\acct($id)->co or appManages($uid, $id)) and $one = appAccount($id, $uid, $name)) $accounts[] = $one;
  }
  return ['uid' => (int) $uid, 'name' => r\acct($uid)->fullName, 'admin' => !$only && r\acct($uid)->admSeeAccts, 'accounts' => $accounts, 'lockedTo' => $locked];
}

/**
 * Return the company the token is locked to, if it is locked now (not within a manager's unlock), else 0.
 */
function appLocked($row) {return ($row and $row->lockedTo and (int) $row->unlockedUntil < now()) ? (int) $row->lockedTo : 0;}

/**
 * Return the one account the token reaches, or 0 if not limited to one: a token from a legacy device's move reaches only that device's account (onlyAcct),
 * and a cash register only its company (see appRegisterOnly()).
 */
function appOnly($row) {return $row ? ((int) ($row->onlyAcct ?? 0) ?: appRegisterOnly($row)) : 0;}

/**
 * Return the company a cash register's token reaches, or 0: a locked token reaches only its company, and so does one unlocked by another manager
 * than the token's member (only the member's own password or card opens the member's other accounts).
 */
function appRegisterOnly($row) {return ($row and $row->lockedTo and (appLocked($row) or $row->unlockedBy != $row->uid)) ? (int) $row->lockedTo : 0;}

/**
 * Make a one-time code (good for APP_CODE_SECS) that opens the live page $to as the token's member, acting for $account (node redeems it). Return the code.
 */
function appCode($uid, $tokenId, $account, $to) {
  $code = bin2hex(random_bytes(16));
  db\insert('app_codes', ['uid' => $uid, 'tokenId' => $tokenId, 'account' => $account, 'codeHash' => appHash($code), 'dest' => $to, 'expires' => now() + APP_CODE_SECS]);
  return $code;
}

/**
 * Return whether the member manages the company (the "manage" permission, or an admin's equivalent): only a manager may make the app the company's cash register.
 */
function appManages($uid, $id) {return ($a = r\acct($id, $uid) and $a->can(B_MANAGE));}

/**
 * Return one account as the app keeps it: uid, name, isCo, tips (a company whose charges offer the customer a tip), photo (a data URL of the thumbnail, so it shows offline, or NULL),
 * and device (what the transaction screens need: the account's ids and QR, or NULL if the account can't use the app yet).
 * The old app's deviceId and cardCode stay off the phone: the app's transactions go with its token (see /cgpay/tx).
 */
function appAccount($id, $agent, $name = '') {
  include_once R_ROOT . '/forms/api.inc';
  if (!$a = r\acct($id, $agent)) return NULL;
  $photo = $a->thumb ? 'data:image/jpeg;base64,' . base64_encode($a->thumb) : NULL;
  $device = accountInfo($a, $a->fullName, APP_API_VERSION);
  return ['uid' => (int) $id, 'name' => $name ?: $a->bestName, 'isCo' => (bool) $a->co, 'tips' => ($a->co and $a->coCan(CO_TIP)), 'photo' => $photo, 'device' => $device ? just('accountId qr isCo name selling real', $device) : NULL];
}

/**
 * Return whether the member may act for the account: a relation with permission, or an admin's reach (the rules of change-account, see changeWho()).
 */
function appMayAct($uid, $id) {
  if ($id == $uid) return TRUE;
  if (!$a = r\acct($id, $uid)) return FALSE;
  if ($a->co) return $a->can(B_MANAGE); // the app acts for a company only as its manager (see appManages())
  return $a->can() or ($a->admin and ($a->admRegion or $a->community == $a->agentA->community));
}

/**
 * Return the live token row for the token, slid forward; or FALSE after replying that the token is not good.
 */
function appRow($token) {
  $now = now();
  $row = appTagOk((string) $token) ? db\row('app_tokens', 'tokenHash=:h AND revoked IS NULL AND expires>:now', ['h' => appHash($token), 'now' => $now]) : NULL;
  if (!$row) {appErr('bad-token', X_UNAUTH); return FALSE;}
  return appSlide($row);
}

/**
 * Slide the token's expiry (and a manager's unlock) forward, since it is in use, and return the row.
 */
function appSlide($row) {
  $now = now();
  db\update('app_tokens', ['id' => $row->id, 'lastUsed' => $now, 'expires' => $now + APP_TOKEN_DAYS * DAY_SECS]);
  if ((int) $row->unlockedUntil < $now) return $row;
  // only while the unlock still runs in the table: a lock (or an end of the unlock) written since $row was read must stand
  db\q('UPDATE app_tokens SET unlockedUntil=LEAST(:soon, unlockedAt+:most) WHERE id=:id AND unlockedUntil>=:now', ['soon' => $now + APP_UNLOCK_SECS, 'most' => APP_UNLOCK_MAX_SECS, 'id' => $row->id, 'now' => $now]);
  $row->unlockedUntil = db\get('unlockedUntil', 'app_tokens', 'id=:id', ['id' => $row->id]);
  return $row;
}

/**
 * Return the token a live-site session was opened from (app_tokens.id), slid forward; or NULL if the session must end:
 * the token no longer works, or it is a cash register that has locked again (unused for APP_UNLOCK_SECS, or locked by the app).
 */
function appSessionRow($id) {
  $row = db\row('app_tokens', 'id=:id AND revoked IS NULL AND expires>:now', ['id' => $id, 'now' => now()]);
  return ($row and !appLocked($row)) ? appSlide($row) : NULL;
}

/**
 * End this live-site session if it was opened from an app token that no longer allows it (see appSessionRow()), and send the page back to the app.
 * Called on every live-site page of a session opened from the app.
 */
function appGate($id) {
  if (appSessionRow($id)) return;
  db\del('sessions', 'ssid', session_id());
  session_unset();
  r\setAcct(NULL);
  header('Location: ' . (CGPAY_URL ?: '/'));
  exit();
}

/**
 * Return the one account this live-site session may act for (a cash register's company, see appOnly()), or 0 if it is not limited.
 */
function appSessionOnly() {return ($id = w\svar('appToken')) ? appOnly(appSessionRow($id)) : 0;}

/**
 * Mark a one-time value used (kept with the one-time codes, by hash) and return whether this call was the first to use it.
 */
function appClaim($s, $uid, $expires) {
  return (bool) db\q('INSERT IGNORE INTO app_codes SET uid=:uid, account=:uid, codeHash=:h, dest=:dest, expires=:expires, usedAt=:now', ['uid' => $uid, 'h' => appHash($s), 'dest' => '', 'expires' => $expires, 'now' => now()])->rowCount();
}

/**
 * Return the uid the identifier names (an account code, email, phone number or name), or NULL.
 */
function appFind($identifier) {
  if ($uid = r\loginString($identifier)) return $uid;
  if (!preg_match('/^[\+\(\)\.\- 0-9]{7,}$/', $identifier)) return NULL;
  $phone = u\cry('P', u\fmtPhone($identifier, '+n'));
  return db\get('uid', 'users', 'phone=:phone ORDER BY :IS_CO', compact('phone')) ?: NULL;
}

/**
 * Return whether this installation is trusted for the member (signed in with MFA before, and not revoked everywhere since).
 */
function appTrusted($uid, $deviceKey) {
  return $deviceKey and db\exists('app_tokens', 'uid=:uid AND deviceHash=:h AND trusted=1', ['uid' => $uid, 'h' => appHash($deviceKey)]);
}
