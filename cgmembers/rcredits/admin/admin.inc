<?php
/**
 * @file
 * CG admin
 error_reporting(E_ALL);
 ini_set("display_errors", 1);
*/
namespace CG\Admin;

use CG as r;
use CG\DB as db;
use CG\Backend as be;
use CG\Util as u;
use CG\Admin as a;
use CG\Web as w;
use CG\Testing as t;
use CG\QR as qr;

/**
 * Return whether existing accounts may be wiped: only on a developer's own machine (see localDb).
 */
function mayReset() {global $testOnline; return (LOCAL_DB and !(test() and nn($testOnline)));}

/**
 * Set up the accounts of a server that has none: just the basic ones, and on a developer's own machine also the test accounts (Abe One etc).
 */
function setupNewServer() {if (a\setupBasicAccounts() and mayReset()) a\makeTestAccounts();}

/**
 * Set up the basic user accounts and relations, always from scratch, so the tests and a new server start with the same ones.
 * Called for a server with no accounts (see setupNewServer) and from test setup. On an online server that has any account, change nothing.
 * The admin's password is random (see tellNewPass), except on a developer's own machine.
 * To prepare for export for developers, f('t.clear');
 * @return whether the accounts were set up
 */
function setupBasicAccounts($withEIN = TRUE) {
  $keys = ray('uid community name fullName email country minimum flags');
  $flags = u\bit([B_CO, B_OK, B_UP]); // for each community
  
  if (mayReset()) db\q('TRUNCATE users'); elseif (db\exists('users', 'uid<>0')) return FALSE;
  if (!db\exists('users', 'uid=0')) db\insert('users', ['uid' => 0], 'uid'); // required for signed-out messages (w\say())
  
  $q = db\q('SELECT region,fullName,st,zips,postalAddr,federalId,hasServer FROM r_regions');
  while ($row = $q->fetchAssoc()) { // create all regions
    extract($row);
    if (!$hasServer) continue;
    //    if (isDEV and !in_array($region, [R_SERVER_ID])) continue; // don't slow the tests down
    $fullName = $fullName ?: db\get('name', 'r_states', 'abbreviation=:st', compact('st'));
    $email = u\shortName($fullName) . '@' . CG_DOMAIN;
    $fullName = PROJECT . ' ' . $fullName;
    $uid = r\serverUid($region);
    $activated = R_LAUNCH;
    $state = r\stateNum($st);
    $values = array($uid, $uid, $region . '.', $fullName, $email, R_COUNTRY_ID, 0, $flags);
    $info = array_combine($keys, $values);
    list ($address, $city, $zot1, $zot2) = u\parseAddr($postalAddr); // don't overwrite state or zip
    $info += compact(ray('postalAddr address city state activated' . ($withEIN ? ' federalId' : '')));
    $serverA = new r\Acct($info);
    $serverA->update(compact('zips'));
    $serverA->update('created', R_LAUNCH); // a date in the past makes tests work better
    $serverA->setCoBit(CO_OUROWN);
  }
  //$region = db\get("CONCAT(iso_code, 'A')", 'r_countries', 'id=:country', compact('country'));
  
  $values = array(1, 0, 'admin', t('System Administrator'), r\regionField('email'), 0, 0, u\bit([B_OK, B_ADMIN, B_CO]));
  $info = array_combine($keys, $values);
  $a1 = new r\Acct($info); // set up system admin record (uid=1)
  if (mayReset()) $a1->update('pass', 'k'); else tellNewPass($a1); // on a developer's machine, any non-empty password lets admin sign in with any other (see formSignin)

  foreach (ray(t('2:PlaceHolder One,3:PlaceHolder Two')) as $k => $v) {
    $name = str_replace(' ', '', mb_strtolower($v));
    $values = array($k, 0, $name, $v, 'z@o.t', 0, 0, 0);
    $info = array_combine($keys, $values);
    new r\Acct($info);
  }  

  $flagsCo = u\bit([B_MEMBER, B_CONFIRMED, B_OK, B_CO]); // flags for an active company account

  $values = array(r\qo('NEWAAB')->id, $serverA->id, u\shortName(PROJECT), PROJECT, CGF_EMAIL, US_COUNTRY_ID, 0, $flagsCo);
  $info = array_combine($keys, $values);
  $logoUrl = preg_replace('~https?://~', '', BASE_URL . '/rcredits/images/logo80.png');
  $info += ray('legalName phone address city state postalAddr zip helper logo',
    CGF_LEGALNAME, u\fmtPhone(CGF_PHONE, '+n'), CGF_ADDRESS, CGF_CITY, R_STATE_ID, CGF_POSTALADDR, CGF_ZIP, 1, $logoUrl);
  $cgf = new r\Acct($info);
  setV('cgf_uid', $cgf->id);
  $cgf->update('emailCode website activated created', '1495kJHm0h145PHh2345h', 'cg4.us', R_LAUNCH, R_LAUNCH);
  if ($withEIN) $cgf->update('federalId', CGF_EIN);
  $cgf->reread(); // keeps tests from dying when using CGF as a funder for doBalance immediately after recreating the db

  $canKeys = 'uid name fullName community flags';
  new r\Acct(ray($canKeys, UID_REGULARS, t('regulars'), PROJECT, $cgf->community, $flagsCo));
  new r\Acct(ray($canKeys, UID_ROUNDUPS, t('roundups'), PROJECT, $cgf->community, $flagsCo));
  new r\Acct(ray($canKeys, UID_CRUMBS, t('crumbs'), PROJECT, $cgf->community, $flagsCo));
  new r\Acct(ray($canKeys, UID_STEPUPS, t('stepups'), PROJECT, $cgf->community, $flagsCo));
  new r\Acct(ray($canKeys, UID_BANK, t('cttyfund'), t('Bank'), r\serverUid(), $flagsCo));
  new r\Acct(ray($canKeys, UID_OUTER, t('txs-outer'), t('Txs Outer'), r\serverUid(), $flagsCo));
  
  db\q('TRUNCATE changes');
  return TRUE;
}

/**
 * Give the account a random password strong enough for an admin and return it.
 * 10 characters from a 64-character set (capitals, lower case, digits and 8 punctuation marks, no look-alikes), all four kinds
 * present: about 59 bits, roughly 90 years on average for an attacker who stole the hash and tries a hundred million guesses a second.
 */
function randomAdminPass($a) {
  $abc = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789!#$%*+=?';
  do {
    for ($pass = '', $i = 0; $i < 10; $i++) $pass .= $abc[random_int(0, strlen($abc) - 1)];
  } while (!u\strongPass($pass, u\pwAvoid($a)));
  $a->update(['pass' => $pass]);
  return $pass;
}

/**
 * Give the account a random password and email it. Test, dev and staging send no email, and test and dev show theirs to anyone
 * (Show email), so there the password goes in a file only the site's own user can read.
 */
function tellNewPass($a) {
  global $testNoMail;
  $body = t('%name has a new password on %site: %pass', ['name' => $a->fullName, 'site' => BASE_URL, 'pass' => randomAdminPass($a)]);
  if (test() ? nn($testNoMail) : !(isPRODUCTION or isDEMO)) {
    $mask = umask(077);
    file_put_contents(ADMIN_PASS_FLNM, "$body\n");
    umask($mask);
    return chmod(ADMIN_PASS_FLNM, 0600);
  }
  return r\rMail('', [ADMIN_PASS_EMAIL => t('Admin')], ray('noFrame subject body', TRUE, t('New admin password'), $body));
}

/**
 * Return the password and card code for Abe One, the standard test administrator. The server's own config may give either.
 * Otherwise a developer's machine uses the published ones. An online server must not, since anyone can read them: there the
 * card code is random and the password is left out, for tellNewPass() to set.
 */
function adminLogin($cardCode) {
  global $testAdminLogin; // (tests only) as the config would give them
  [$pass, $code] = test() ? ($testAdminLogin ?: ['', '']) : [TEST_ADMIN_PASS, TEST_ADMIN_CARD_CODE];
  $local = (mayReset() and !(test() and nn($GLOBALS['testDemo'])));
  return ['cardCode' => $code ?: ($local ? $cardCode : r\cardCode())] + (($pass or $local) ? ['pass' => $pass ?: 'k'] : []);
}

/**
 * Re-setup the test cards on the DEMO server (or other dev server).
 * @param bool $print: if true show corresponding objects for mocking in the app
 * Abe is the administrator. Bea manages Citre. Flo manages Gisette, which is fiscally sponsored. Each company has just that one relation.
 * Individuals: Abe, Bea, Dee, Eli, Flo, Hal, Ida (password k). Companies: Citre, Gisette.
 * Except on a developer's own machine, Abe gets a password and card code nobody can read here (see adminLogin).
 */
function makeTestAccounts($print = FALSE) {
  global $mya, $channel;
  if (isPRODUCTION) return w\say(t('Make test accounts only on staging, testing, demo, or dev'), 'err'); // protects even if constant not set
  require_once R_ROOT . '/cg-qr.inc';

  if (!db\exists('users', 'uid=:DEMO_CTTY')) new r\Acct(ray('uid community fullName email flags', DEMO_CTTY, DEMO_CTTY, t('Common Good Example'), R_ADMIN_EMAIL, u\bits('ok co cgc up'))); // create a bogus community

  $testAccts = [
    'a' => [0, 'Abe One'],
    'b' => [0, 'Bea Two'],
    'c' => [1, 'Citre'],
    'd' => [0, 'Dee Four'],
    'e' => [0, 'Eli Five'],
    'f' => [0, 'Flo Six'],
    'g' => [1, 'Gisette'],
    'h' => [0, 'Hal Ate'],
    'i' => [0, 'Ida Nine'],
  ];

  $info0 = ray('dob helper floor pin community activated', strtotime('11/1/2002'), 1, -9999, '1234', DEMO_CTTY, now());
  
  foreach ($testAccts as $id => $vs) {
    $d = (ord($id) - ord("a") + 1);
    $ID = strtoupper($id);
    extract(array_combine(ray('co fullName'), $vs));
    $uid = t\uid(strtoupper(TEST_QID_HD . $id));
    $testUids[] = $uid;
    
    $name = u\shortName($fullName);
    $emailCode = $cardCode = "12345$id";
    $flags = u\bits('ok member confirmed carded ided debt');
    if ($co) $flags |= u\bit('co');
    $email = "$id@example.com";
    $phone = u\fmtPhone("700-000-000$d");
    $federalId = "00000000$d";
    $location = "{$ID}ton, MA";
    $postalAddr = "10$d Demo St., $location 1000$d";
    list ($address, $city, $state, $zip) = u\parseAddr($postalAddr);
    $state = r\stateNum($state);
    $info = $info0 + compact(ray('uid fullName name flags cardCode emailCode email phone federalId postalAddr address city state zip'));
    if (!$co) $info['pass'] = 'k';
    if ($id == 'a') {
      unset($info['pass']);
      $info = ($login = adminLogin($cardCode)) + $info;
    }

    if ($a = a($uid)) $a->update($info); else $a = new r\Acct($info);
    if (!$a->co) a\photoFromFile($a);

    $selling = 'null';
    if ($id == 'c') a(TEST_QID_HD . 'c')->update('selling', $selling = "groceries\ngifts\nsundries");
    if ($id == 'g') a(TEST_QID_HD . 'g')->update('selling', $selling = 'hardware');
    
    if ($print) {
      $isCo = $co ? 'true' : 'false';
      $accountId = qr\url($a, 'main');
      list ($name, $deviceId, $qr) = [$fullName, "dev$ID", "qr$ID"];
      $firstName = ray($name)[0];
      $info = compact(ray('name location isCo accountId cardCode deviceId selling'));
      if ($co) $coInfo[$id] = $info;
/**/  echo testAcctLine($firstName, $info);
    }
  }
  
  foreach (str_split('abdefhi') as $id) { // the individual accounts
    $a = a(TEST_QID_HD . $id);
    if (in($id, 'b f')) {
      $cid = $id == 'f' ? 'g' : 'c';
      $CID = strtoupper("$cid:$id");
      $coA = a(TEST_QID_HD . $cid);
      $coA->setDftAppCans();
      if ($cid == 'g') $coA->setCoBit(CO_SPONSORED); // Gisette is the fiscally sponsored test company
      if (!r\relation(1, $coA->id, $a->id)) $coA->newRelation(ray('other permission employee otherNum', $a->id, r\perm(B_MANAGE), TRUE, 1));
      $a->update('cardCode2', $cardCode2 = "98765$id");
      foreach (ray(S_CO) as $k) $coA->stepDone($k);
      if ($print) {
        $firstName = ray($a->fullName)[0];
        $info = $coInfo[$cid];
        $info['accountId'] = qr\url(a($coA->id, $a->id), 'main');
        $info['cardCode'] = $cardCode2;
/**/    echo testAcctLine("$firstName/$coA->fullName", $info);
      }
    }
    foreach (ray(S_CARD) as $k) $a->stepDone($k);
    if ($id == 'a') { // Abe is the test administrator, with every permission except the very secure ones
      $a->setBit('admin');
      $a->setAdminBits(array_diff(ray(A_LIST), ray(A_VLIST)));
      if (!isset($login['pass'])) tellNewPass($a);
    }
  }
  
  db\del('txs', 'uid1 IN (:testUids) OR uid2 IN (:testUids)', compact('testUids'));
  db\del('txs2', 'payee IN (:testUids)', compact('testUids'));
  db\del('tx_requests', 'payee IN (:testUids)', compact('testUids'));
  db\q('UPDATE users SET balance=9999 WHERE uid IN (:testUids)', compact('testUids'));
  
  if ($channel == TX_WEB) w\say(t('Done!'));
}

function testAcctLine($key, $info) { // used only by makeTestAccounts() - DO NOT try to put this inside that function (kills tests that call parent function twice)
  $ray = []; foreach ($info as $k => $v) $ray[] = "$k:" . (in($v, 'true false null') ? $v : "'$v'");
/**/  echo "'$key': { " . join(', ', $ray) . " },<br>\n";
}

const MOCK_MARK = '(Made up for testing.)'; // ends the description of every made-up event; the node app looks for it too (mock-ballots.ts)

/**
 * Make a small history of democratic events for the standard test accounts (see makeTestAccounts), to try out the results and the vote
 * managers' pages: three past votes with every type of question, proxies, vetoes and comments, a call for proposals, a meeting, and a vote
 * that is open now. The node app seals the ballots and counts the past votes, as it does real ones, so its URL must be in the config.
 * Safe to run again: it replaces only the events it made itself. It finishes the accounts' steps to being voting members, and gives a
 * proxy only to those who have none.
 * Ballots: for each voter, one entry per option: a grade 0 (E) to 13 (A+), tenths of a percent, a "low-high" range, 1 or 0 for yes or no, or "-" for none;
 * v before it means a veto. Comments (and the reasons for vetoes) are by voter and option number.
 */
function mockupDemocracyHistory() {
  if (isPRODUCTION) return w\say(t('Make up a voting history only on staging, testing, demo, or dev'), 'err');
  foreach (str_split('abdefhi') as $k) {
    if (!$a = a(TEST_QID_HD . $k) or $a->community != DEMO_CTTY) return w\say(t('Make the test accounts first.'), 'err');
    foreach (ray(S_VOTE) as $step) if (!$a->vote) $a->stepDone($step);
    $uids[$k] = $a->id;
  }
  foreach (['d' => 'be', 'h' => 'fa', 'i' => 'hb'] as $k => $choices) { // proxy and alternate
    if (!db\exists('r_proxies', 'person=:uid', ['uid' => $uids[$k]])) foreach (str_split($choices) as $i => $to) db\insert('r_proxies', ['person' => $uids[$k], 'proxy' => $uids[$to], 'priority' => $i + 1]);
  }

  $events = [ // type, name, description, first day and last day (from today), questions: type, text, detail, options (text, minimum, maximum, mandatory), ballots, comments, more
    ['V', 'Spring Priorities Vote', 'What should our community work on first?', -300, -287, [
      ['M', 'What should we work on first?', 'Grade each idea. The best liked one starts this spring.', [['A tool library'], ['A community garden'], ['A repair cafe'], ['A bigger parking lot']],
        ['a' => '11 9 10 2', 'b' => '9 13 8 v', 'd' => '12 8 - 4', 'e' => '6 12 11 v', 'f' => '13 7 9 5'],
        ['b4' => 'It would pave over the garden site.', 'e4' => 'We need fewer cars, not more.', 'b2' => 'I can lend a tiller.', 'f1' => 'I would use it every week.']],
      ['Y', 'Shall we meet every month?', '', [['']], ['a' => '1', 'b' => '1', 'd' => '0', 'e' => '1', 'f' => '1'], ['d1' => 'Every two months is enough for me.']],
      ['E', 'What did we forget to ask about?', '', [['']], ['a' => '-', 'e' => '-', 'f' => '-'],
        ['a1' => 'Rides for people who no longer drive.', 'e1' => 'A way for teenagers to take part.', 'f1' => 'Nothing. Thank you for doing this.']],
    ]],
    ['P', 'Call for Proposals', 'Send in your ideas for the community fund.', -210, -181, []],
    ['V', 'Community Fund Vote', 'How shall we divide this year\'s community fund?', -170, -157, [
      ['B', 'How shall we divide the $10,000 community fund?', 'Give each project a part of the fund.',
        [['Food pantry freezer', 1500, 4000, 1], ['Youth music lessons', 1000, 5000], ['Trail bridge', 2500, 6000], ['Solar panels for the library', 4000, 8000], ['Fireworks', 500, 3000]],
        ['a' => '300 200 300 200 0', 'b' => '400 300 200 100 v', 'd' => '250 250 400 0 100', 'e' => '350 250 300 100 0', 'f' => '300 400 200 50 50', 'h' => '200 300 400 100 0'],
        ['b5' => 'They frighten the animals and the veterans.', 'a1' => 'The old freezer is failing.', 'h3' => 'The stream is not safe to cross in spring.'], ['budget' => 10000]],
      ['R', 'How much should the fund set aside for emergencies?', 'Give the lowest and highest amounts you could accept, in dollars.', [['', 0, 5000]],
        ['a' => '500-1500', 'b' => '1000-2000', 'd' => '0-1000', 'e' => '1000-3000', 'f' => 'v750-1250', 'h' => '500-2500'],
        ['f1' => 'More than that should go to projects now.', 'e1' => 'Last winter cost us almost 2,000.']],
    ]],
    ['I', 'Annual Meeting', 'A potluck, then reports on the funded projects.', -75, -75, []],
    ['V', 'Meeting Place Vote', 'Where shall we meet from now on?', -40, -27, [
      ['M', 'Where shall we meet?', '', [['The library'], ['The town hall'], ['The cafe'], ['Online only']],
        ['a' => '12 9 7 3', 'b' => '10 11 8 v', 'e' => '9 6 12 4', 'h' => '8 12 5 7'], ['b4' => 'Some of us have no good connection.', 'h2' => 'It has a ramp and parking.'], ['optOrder' => 'N']],
      ['Y', 'Shall we share the cost of child care at meetings?', '', [['']], ['a' => '1', 'b' => '1', 'e' => '1', 'h' => '0'], ['h1' => 'Parents could take turns.']],
    ]],
    ['V', 'Plans for Next Year', 'Help choose what we do next year.', -3, 11, [
      ['M', 'Which event shall we hold next summer?', '', [['A street fair'], ['A swimming day'], ['A barn dance']], ['b' => '9 12 6', 'e' => '11 5 v'], ['e3' => 'It is too loud for the neighbors.']],
      ['B', 'How shall we divide $2,400 for events?', '', [['Spring picnic', 300, 1000], ['Summer event', 600, 1800, 1], ['Harvest supper', 300, 1200]], ['b' => '300 450 250', 'e' => '200 600 200'], [], ['budget' => 2400]],
      ['R', 'How many hours a month could a volunteer give?', '', [['', 0, 20]], ['b' => '2-6', 'e' => '4-10'], []],
      ['Y', 'Shall we print a newsletter?', '', [['']], ['b' => '0', 'e' => '1'], ['b1' => 'Email is enough, and it saves paper.']],
    ]],
  ];

  delMockHistory();
  $today = today(now());
  foreach ($events as [$type, $event, $details, $from, $to, $questions]) {
    $start = strtotime("$from days", $today);
    $eid = db\insert('r_events', ['ctty' => DEMO_CTTY, 'details' => "$details " . MOCK_MARK, 'end' => strtotime(($to + 1) . ' days', $today) - 1] + compact(ray('type event start')));
    foreach ($questions as $qu) {
      [$type, $text, $detail, $options, $votes, $said] = $qu;
      $minVeto = in($type, 'B R') ? .05 : NULL;
      $question = db\insert('r_questions', ($qu[6] ?? []) + ['event' => $eid, 'optOrder' => 'S', 'created' => $start] + compact(ray('type text detail minVeto')));
      $ids = [];
      foreach ($options as $i => $o) {
        [$text, $minimum, $maximum, $mandatory] = $o + ['', 0, 0, 0];
        $ids[] = db\insert('r_options', ['displayOrder' => $i, 'created' => $start, 'modified' => $start] + compact(ray('question text minimum maximum mandatory')));
      }
      foreach ($votes as $k => $grades) $ballots[] = ['question' => $question, 'voter' => $uids[$k], 'created' => $start + 3600 * (9 + ord($k) - ord('a')), 'votes' => mockVotes($ids, $grades, $k, $said)];
    }
  }

  if (!$res = r\nodePost('/api/democracy/mock', compact('ballots')) and !test()) {
    delMockHistory();
    return w\say(t('The node app did not take the ballots, so there is no made-up history.'), 'err');
  }
  w\say(t('Done! The made-up history has %n events.', ['n' => \count($events)]));
}

/** Return one made-up ballot as the node app wants it. See mockupDemocracyHistory(). */
function mockVotes($ids, $grades, $k, $said) {
  foreach (explode(' ', $grades) as $i => $g) {
    $veto = ($g[0] == 'v');
    [$grade, $gradeMax] = array_map(fn($v) => $v === '' ? -1 : (int) $v, explode('-', trim($g, 'v') . '-')); // -1 is a blank
    $res[] = ['option' => $ids[$i], 'text' => $said[$k . ($i + 1)] ?? ''] + compact(ray('grade gradeMax veto'));
  }
  return $res;
}

/** Delete what mockupDemocracyHistory() made, except the proxies. */
function delMockHistory() {
  foreach (db\col('id', 'r_events', 'ctty=:DEMO_CTTY AND details LIKE :mark', ['mark' => '%' . MOCK_MARK]) as $eid) {
    foreach (db\col('id', 'r_questions', 'event=:eid', compact('eid')) as $question) {
      foreach (ray('r_options r_ballots r_sealed_ballots') as $tnm) db\del($tnm, 'question=:question', compact('question'));
    }
    db\del('r_questions', 'event=:eid', compact('eid'));
    db\del('r_events', 'id=:eid', compact('eid'));
  }
}

/**
 * Return every table:field holding an account ID, with :D if its rows may be deleted with the account (see changeUid).
 */
function uidTables() {
  return [ // all cg tables are listed, to be sure we don't leave any out (D=deletable)
    // messages
    'admins:uid:D',
    'app_codes:uid:D',
    'app_codes:account:D',
    'app_migrations:uid:D',
    'app_migrations:account:D',
    'app_tokens:uid:D',
    'device_trust:uid:D',
    'signin_codes:uid:D',
    'changes:rid:D', // sometimes rid is a uid
    'changes:changedBy:D',
    'grants:uid',
    // ofac
    'people:uid',
    // phinxlog
    // posts
    // post_cats
    // r_areas
    // r_bad
    'r_ballots:voter',
    'r_ballots:proxy',
    // r_banks
    'r_boxes:uid:D',
    'u_company:uid:D', // this gets tracked
    // r_countries
    'r_criteria:ctty:D',
    'r_do:uid:D',
    'r_events:ctty',
    'r_honors:uid:D', // honors are deletable if donation never completed
    // r_industries
    'r_investments:coid',
    'r_investments:clubid',
    'r_invites:inviter',
    'r_invites:invitee:D',
    'r_ips:uid:D',
    'r_near:uid1:D',
    'r_near:uid2:D',
    // r_nonces
    'r_notices:uid:D',
    // r_options
    // r_pairs
    'r_proposals:ctty',
    'r_proxies:person:D',
    'r_proxies:proxy:D',
    // r_questions
    'r_ratings:uid',
    // r_regions
    // r_states
    // r_shares',
    'r_stakes:uid',
    'r_stakes:clubid',
    'r_stats:ctty:D',
    'r_tous:uid:D',
    // r_transit
    // r_usd2
    'r_user_industries:uid:D',
    // r_votes
    'sessions:uid:D',
    // tx_bads
    'tx_disputes:uid',
    'tx_disputes:agentUid',
    'tx_entries:uid',
    'tx_entries:agentUid',
    'tx_hdrs:actorId',
    'tx_hdrs:actorAgentId',
    'tx_requests:payer:D', // this gets tracked
    'tx_requests:payee:D', // this gets tracked
    'tx_rules:from:D',
    'tx_rules:to:D',
    'tx_rules:payer:D', // only when payerType is REF_ACCOUNT
    'tx_rules:payee:D', // only when payeeType is REF_ACCOUNT
    'tx_timed:from:D',
    'tx_timed:to:D',
    'tx_timed:payer:D', // only when payerType is REF_ACCOUNT
    'tx_timed:payee:D', // only when payeeType is REF_ACCOUNT
    'txs2:payee',
    'u_focuses:uid:D',
    // u_groups
    'u_groupies:uid:D',
    'u_photo:uid:D', // this gets tracked
    'u_relations:main:D', // this gets tracked
    'u_relations:other:D', // this gets tracked
    'u_shout:uid:D', // this gets tracked
    // variable

    'users:jid', // users must be last, because it's the main table for what we're deleting/changing
    'users:uid:D',
    'users:helper',
    'users:community',
  ];
}

/**
 * Return the SQL criteria for an account's rows in a table:field of uidTables() (the account ID is :oldUid).
 */
function uidWhere($table, $field) {
  $where = "`$field`=:oldUid";
  if (in($table, 'tx_rules tx_timed') and in($field, 'payer payee')) $where .= " AND `{$field}Type`=:REF_ACCOUNT";
  if ($table == 'changes' and $field == 'rid') $where .= " AND `table`='users'";
  return $where;
}

/**
 * Return the first table:field with records that keep the account from being deleted (transactions and the like), or '' if it can be.
 * deleteUid clears users:jid and users:helper itself, so those do not count.
 */
function deleteBlocker($uid) {
  foreach (uidTables() as $one) {
    list ($table, $field, $deletable) = explode(':', $one . '::');
    if (!$deletable and !in("$table:$field", 'users:jid users:helper people:uid') and db\exists($table, uidWhere($table, $field), ['oldUid' => $uid])) return "$table:$field";
  }
  return '';
}

/**
 * Assign the given account a new id (or delete it).
 * @param int $oldUid: record ID of the account to change or delete
 * @param int $newUid: the new record ID to give the account (defaults to next available)
 * @param assoc $variant: one of the following values:
 *   change: change the uid
 *   unusable: mark the old account record ID as unusuable
 *   delete: delete the account rather than giving it a new ID (called by a\deleteAccount)
 *   undelete: reverse an account deletion
 *   merge: change references to the old account ID but instead of changing the uid of the account itself, delete the account
 * @return TRUE if successful else NULL
 */
 
const ONE_MERGE = 'admins u_company u_photo r_ratings u_shout';

function deleteUid($oldUid) {return a\changeUid($oldUid, 0, 'delete');}
function unDeleteUid($oldUid) {return a\changeUid($oldUid, 0, 'undelete');}

function changeUid($oldUid, $newUid = 0, $variant = 'change') {
  global $mya;
  foreach (ray('change unusable delete undelete merge') as $k) {
    if ($$k = ($variant == $k)) $gotVariant = TRUE;
  }
  if (!nn($gotVariant)) return err(t('"%variant" is not a legal variant for changeUid.', compact('variant')));

  if ($unusable or $merge) $change = TRUE;
  
  if (is_object($oldUid)) $oldUid = $oldUid->id;
  foreach (ray('oldUid newUid') as $k) if (!is_numeric($$k)) return err(t('bad account ID "%k"', 'k', $$k));
  
  $subs = uidTables();
  
  flog(t('Calling changeUid variant "%variant" for oldUid %oldUid.', compact(ray('variant oldUid'))));

  if ($undelete) {
    $uid = $oldUid;
    $DBTX = \db_transaction();
    if (!db\undel('u_company', compact('uid'))) return dbtxErr($DBTX);
    if (!db\undel('u_photo', compact('uid'))) return dbtxErr($DBTX);
    if (!db\undel('u_shout', compact('uid'))) return dbtxErr($DBTX);
    if (!db\undel('u_relations', ray('main', $uid))) return dbtxErr($DBTX);
    if (!db\undel('u_relations', ray('other', $uid))) return dbtxErr($DBTX);
    if (!db\undel('users', compact('uid'))) return dbtxErr($DBTX);
    unset($DBTX);
    return w\say(t('Recovered!'));
  }

  if (!$a = r\acct($oldUid)) return w\err(t('That account does not exist.'));
//  if ($mya and $a->id == $mya->id and $delete) return w\say(t('You can\'t delete the uid of an acct while it\'s the current acct.'), 'err');

  if ($merge and $qs = db\col('question', 'r_ballots', ray('voter', $oldUid)) 
    and db\exists('r_ballots', 'voter=:newUid AND question IN (:qs)', compact(ray('newUid qs')))) {
    return w\err(t('Both of those accounts have voted on the same question, so they cannot be merged.'));
  }

  $nm = $a->fullName;
  $oldQid = r\qid($oldUid);
  
  if ($change and !$newUid) {
    $region = $a->zip ? r\region($a->country, $a->state, $a->zip) : r\communityId();
    $newUid = r\Acct::nextId($region);
  }

  $DBTX = \db_transaction();
  
  if ($delete or $merge) {
    flog(t('. fixing jid and helper'));
    foreach (ray('jid helper') as $fnm) db\q("UPDATE users SET $fnm=:newUid WHERE $fnm=:oldUid", compact(ray('oldUid newUid'))); // don't leave a hanging joint account partner or helper
    $pUid = $newUid ?: NULL;
    flog(t('. fixing people'));
    db\q('UPDATE people SET uid=:pUid WHERE uid=:oldUid', compact(ray('pUid oldUid')));
  }
  
  if ($delCtty = ($delete and $a->isCtty)) { // deleting a community (merge into Seedpack)
    flog(t('. deleting community account'));
    db\del('users', 'uid', $oldUid);
    $unusable = $delete = FALSE; // don't actually delete anything except the account record
    $newUid = r\serverUid(); // Seedpack uid
  }

  foreach ($subs as $one) {
    list ($table, $field, $deletable) = explode(':', $one . '::'); // if deleting and not deletable, set to empty
    if ($delCtty and $table == 'users') continue; // for ctty deletion, skip users (already done)
    flog(t('%table: %field', compact(ray('table field'))));
    $where = uidWhere($table, $field);
    
    if ($delete) {
      if ($deletable) {
        db\del($table, $where, compact('oldUid'));
      } elseif (db\exists($table, $where, compact('oldUid'))) {
        $DBTX->rollback(); 
        return w\say(t('Account "%nm" has record(s) in table %table (field %field), so it cannot be deleted.', compact(ray('nm table field'))), 'err');
      }
    } else { // change
      if ($merge) merge($table, $field, $oldUid, $newUid);
      flog(t('. changing old to new'));
      db\qTry("UPDATE $table SET `$field`=:newUid WHERE $where", compact('newUid', 'oldUid')); // has no effect if record was deleted or new exists
    }
  }

  if ($unusable) {
    list ($uid, $name, $email) = array($oldUid, "unusable-$oldQid", "unusable$oldQid@" . CG_DOMAIN);
    flog(t('. marking account unusable'));
    db\insert('users', compact(ray('uid name email')), 'uid'); // mark old uid unusable
  } elseif ($merge) {
    $newA = r\acct($newUid);
    $notes = r\stampNote(t('duplicate account %oldQid merged into this account', compact('oldQid'))) . ($a->notes ?: '');
    if ($oldNotes = $a->notes) $notes .= "\n" . t('---- notes from duplicate account %oldQid:', compact('oldQid')) . "\n" . $oldNotes;
    $newA->update('notes', $notes);
    flog(t('. deleting account'));
    db\del('users', 'uid', $oldUid);
  }
  
  flog(t('. deleting self-dealing records'));
  db\q('DELETE FROM u_relations WHERE main=other');
  db\q('DELETE FROM r_proxies WHERE person=proxy');
  db\q('DELETE FROM tx_requests WHERE payer=payee');
  db\q('DELETE FROM r_near WHERE uid1=uid2');
  foreach (ray('tx_rules tx_timed') as $table) db\q("DELETE FROM $table WHERE `from`=`to` OR (`payer`=`payee` AND payerType=payeeType)");
  
  unset($DBTX); // commit (it's okay for this to be before deleting files)

  $newQid = r\qid($newUid);
  foreach ([R_PICTURE_DIR, PHOTOID_DIR . '/'] as $dir) { // original card photo(s) if any AND photo ID file(s) if any
    foreach (glob("$dir/$oldQid.*") as $flnm) {
      flog(($delete ? t('deleting ') : t('renaming ')) . $flnm);
      if ($delete) u\deleteFile($flnm); else rename($flnm, str_replace("/$oldQid.", "/$newQid.", $flnm));
    }
  }
  
  if ($mya and $mya->admChangeUid) {
    $what = $merge ? t('merged into ') . $newUid 
    : ($change ? t('changed to ') . $newUid 
    : ($delete ? t('deleted') : t('recovered')));
    w\say(t('<h2>Success</h2>Account %nm has been %what.', compact(ray('nm what'))));
    $url = $undelete ? "change-account/acct=$uid" : ($delete ? '/sadmin/panel' : "change-account/acct=$newUid");
    return w\go($url);
  }
  return TRUE;
}

/**
 * Handle merging the $table record where $field is $oldUid into $table where $field is $newUid.
 */
function merge($table, $field, $oldUid, $newUid) {
  if ($table == 'u_relations' and $field2 = ($field == 'main' ? 'other' : 'main')
    and $ids = db\col('oldx.reid', "u_relations oldx JOIN u_relations x USING($field2)",
      "oldx.$field=:oldUid AND x.$field=:newUid", compact(ray('oldUid newUid')))) {
    flog(t('. deleting old u_relations records'));
    foreach ($ids as $reid) db\del($table, 'reid', $reid); // keep just the new one
  } elseif ($table == 'r_proxies' and $field2 = ($field == 'person' ? 'proxy' : 'person')
    and $ids = db\col('oldx.id', "r_proxies oldx JOIN r_proxies x USING($field2,priority)",
      "oldx.$field=:oldUid AND x.$field=:newUid", compact(ray('oldUid newUid')))) {
    flog(t('. deleting old r_proxies records'));
    foreach ($ids as $id) db\del($table, 'id', $id); // keep just the new one
  } elseif ($table == 'r_stakes' and $oldRows = db\rows('clubid, stake, request', 'r_stakes', ray('uid', $oldUid))) { // combine (add)
    flog(t('. combining r_stakes amounts'));
    foreach ($oldRows as $oldRow) {
      if ($newRow = db\get('stakeId, stake, request', 'r_stakes', ray('clubid uid', $oldRow->clubid, $newUid))) {
        extract((array) $newRow);
        $stake += $oldRow->stake;
        $request += $oldRow->request;
      } else $stakeId = NULL;
      db\updateOrInsert('r_stakes', ray('stakeId stake request', $stakeId, $stake, $request), 'stakeId');
    }
    flog(t('. deleting old r_stakes records'));
    db\del($table, $field, $oldUid);
  } elseif (in($table, ONE_MERGE) and db\exists($table, ray($field, $newUid))) {
    flog(t('. deleting old record'));
    db\del($table, $field, $oldUid); // keep just the new one
  } // else fall through to change oldUid to newUid
}

function dbtxErr($DBTX, $msg = 'FAILED') {$DBTX->rollback(); return w\say($msg);}

/**
 * Return a list of signup steps remaining for the given account.
 */
function showSteps($a) {
  if ($a->task) {
    $steps0 = ray(r\taskSteps($a->task));
  } else $steps0 = array_unique(ray(join(' ', $a->co ? [S_CO] : [S_PERSON, S_CARD, S_SELL, S_VOTE])));
  
  foreach ($steps0 as $step) {
    $class = $a->stepIsDone($step) ? 'step-done' : 'step-not-done';
    $steps[] = "<span class=\"$class\">$step</span>";
  }
  return join(' ', $steps);
}

/**
 * Return a list of possible tasks, highlighting which are active, done, and not done.
 */
function showTasks($a) {
  $help = ray(t('person:minimal individual signup,co:minimal company signup,card:qualifying for a %PROJECT card,sell:qualifying to accept %PROJECT payments as an individual,vote:qualifying (as an individual) to participate in %PROJECT Democracy,partner:minimal signup (individual or company) jointly with a partner organization'));
  foreach (ray($a->co ? S_COTASKS : S_PTASKS) as $task) {
    $class = $task == $a->task ? 'task-active' : ($a->stepsDone($task) ? 'task-done' : 'task-not-done');
    $task = w\popHelp($task, $help[$task]);
    $tasks[] = "<span class=\"$class\">$task</span>";
  }
  return join(' ', $tasks);
}
  

/**
 * Return a description of the account's recent purchase activity (sales activity for companies).
 */
function showActivity($a) {
  $uid = $a->id;
  $when = u\plusMonths(-3);
  $count = $a->co ? db\count('txs_prime','uid2=:uid AND created>:when', compact('uid', 'when'))
  : db\count('txs', 'uid1=:uid AND uid2<>:CGID AND created>:when', compact(ray('uid when')));
  $ret = t('%count %what', 'count what', $count, $a->co ? t('sales') : t('purchases'));
  foreach (ray('created activated signed') as $k) $subs[$k] = $a->$k ? fmtDt($a->$k) : t('NO');
  $subs['use'] = fmtDt($a->ok ? $a->access : $a->login);
  $ret .= t(' in the past 3 months (created %created, signed %signed, activated %activated, last use/signin %use)', $subs);
  return $ret;
}

/**
 * Return a list of the account's relations.
 */
function showRelations($a) {
  global $mya, $base_url;
  $uid = $a->id;
  $jid = $a->jid ?: 0;
  $ret = '';
  $sql = <<<EOF
    SELECT IF(r.main=:uid, other, main) AS them, main, IF(r.main=:uid, u2.fullName, u1.fullName) as who, 
    permission, r.:IS_EMPLOYEE AS employee, r.:IS_OWNER AS owner, r.:IS_DRAW AS draw,
    r.:IS_CUSTOMER AS customer, r.:IS_AUTOPAY AS autopay, u1.:IS_CO AS iCo, u2.:IS_CO AS uCo
    FROM u_relations r LEFT JOIN users u1 ON u1.uid=r.main LEFT JOIN users u2 ON u2.uid=r.other
    WHERE :uid IN (r.main, r.other) AND :uid<>:jid AND (permission OR r.:IS_EMPLOYEE OR r.:IS_OWNER OR r.:IS_DRAW OR NOT r.:IS_CUSTOMER)
EOF;
  $q = db\q($sql, compact('uid', 'jid'));
  while ($row = $q->fetchAssoc()) {
    extract($row);
    $permission += B_RELATED; // shift to use bit names
    $extra = '';
    if ($owner and !$iCo and !$uCo) { // family
      $role = t('related to');
      if ($draw) $role .= $uid == $main ? t(' and drawn on by') : t(' and draws on');
    } elseif ($uid == $main) {
      $qo = r\qo($main, $them);
      if ($mya->admManageAccts) $extra = '<small> (' . r\qid($them) . ' / ' . a\cardLink("$main/$them") . ')</small>';
      $role = $owner ? t('owned by')
        : ($draw ? t('drawn on by')
           : ($permission >= B_MANAGE ? t('managed by')
              : (($permission >= B_SELL or $employee) ? t('employs')
                 : ($permission >= B_READ ? t('readable by')
                    : t('probably employs')))));
    } else {
      $role = $owner ? t('owns')
        : ($draw ? t('draws from')
           : ($permission >= B_MANAGE ? t('manages')
              : (($permission >= B_SELL or $employee) ? t('works for')
                 : ($permission >= B_READ ? t('can read')
                    : ($customer ? t('buys from')
                       : t('probably works for'))))));
    }
    $ret .= ($ret ? ', ' : '') . "$role <a href=\"$base_url/change-account/acct=$them\">$who</a>$extra";
  }
  return $ret;
}

define('ID_KEYS', 'id uid uid1 uid2 t.uid myid payer payee main other inviter invitee proxy person owner defaultAgent');

/**
 * Show results of an SSN search, compared to personal data supplied by the member.
 * Updates the moves field, if it isn't set yet.
 */
function ssnShow($a) {
  if (isDEV) return t('no SSN data');
  
  $ssnData = $a->ssnCheck();
  if (!is_array($ssnData)) return "<p class=\"loud\">$ssnData</p>";
  if ($check = nni($ssnData, 'stripe')) return stripeShow($a, (object) $check, nni($ssnData, SSN_ERR_INDEX)) . irsShow($ssnData);
  
  $d = nni($ssnData, 'searchResults') ?: []; // [] for admin without vKeyE
  if ($err = nni($ssnData, SSN_ERR_INDEX)) $rows[] = ["<b class=\"err\">ERROR</b>", $err, '', '', ''];
  $name = $a->fullName . ($a->legalName == $a->fullName ? '' : "<br>$a->legalName");
  $rows[] = array(t('Data Given'), $name, fmtDt(is_numeric($a->dob) ? $a->dob: 0), $a->location(TRUE), '', ''); // is_numeric check for admin without vKeyE
  $name = u\ssnName($one = (object) nn($d['ssnnames']['ssnname']));
  $dob = nn($one->dob) ? fmtDt(strtotime($one->dob)) : ''; // arrives as an empty array if none
  $rows[] = array(t('Found'), $name, $dob, nni($d, 'deathsearchresults') ? '<h1 color="red">DEAD</h1>' : '', '', '');
  
  $counties = [];
  $addresses = nn($d['addresses']['address']) ?: [];
  if (nni($addresses, 'lastname')) $addresses = [$addresses];
  foreach ($addresses as $rec) {
    $rec = (object) $rec;
    $rows[] = array($rec->datereported ? fmtDt(strtotime($rec->datereported)) : '', u\ssnName($rec), $rec->dob ? fmtDt(strtotime($rec->dob)) : '', u\ssnAddr($rec), ucwords(mb_strtolower(pr($rec->county)))); // county was an array once
    if (now() - strtotime(pr($rec->datereported)) < 10 * YEAR_SECS) $counties[pr($rec->county)] = 1;
  }
  if (!$a->moves) $a->update('moves', max(0, count($counties) - 1));
  
  $lines = '';
  foreach ($rows as $rec) {
    list ($head, $name, $dob, $address, $county) = $rec;
    $lines .= "<tr><th>$head</th><td>$name</td><td>$dob</td><td>$address</td><td>$county</td></tr>\n";
  }
  
  $irs = irsShow($ssnData); // an IRS answer for a member checked before Stripe: shown with the old lookup, not instead of it
  return <<< EOF
    <table>
    <tr><th>SSN CHECK</th><th>Name</th><th>BDate</th><th>Address</th><th>County</th></tr>
    $lines
    </table>
    $irs
EOF;
} 

/**
 * Show the IRS's TIN Matching answer for the member's name and SSN (ssnData['irs']: code, at, name, how), if any.
 */
function irsShow($ssnData) {
  if (!is_array($irs = nni($ssnData, 'irs'))) return '';
  $codes = explode(',', t('match,SSN missing or not 9 digits,SSN not issued,name and SSN do not match,invalid request,duplicate request,match,matched an EIN only,match'));
  $code = (int) nni($irs, 'code');
  $what = htmlspecialchars(nni($codes, $code) ?: '?') . " ($code)";
  if (!in($code, [0, 6, 8])) $what = "<b class=\"err\">$what</b>";
  $name = htmlspecialchars((string) nni($irs, 'name'));
  return "<table><tr><th>IRS TIN MATCH</th><td>$what</td><td>$name</td><td>" . fmtDt(nni($irs, 'at')) . '</td><td>' . htmlspecialchars((string) nni($irs, 'how')) . "</td></tr></table>\n";
}

/**
 * Show the cgpay app's Stripe Identity check (ssnData['stripe']: id, status, at, name, dob, code), next to the data the
 * member gave, with a link to the verification session in Stripe's Dashboard.
 */
function stripeShow($a, $check, $err) {
  $h = function ($s) {return htmlspecialchars((string) $s);};
  $mode = u\starts(STRIPE_PUBLIC, 'pk_test') ? 'test/' : '';
  $id = $h(nn($check->id));
  $link = "<a href=\"https://dashboard.stripe.com/{$mode}identity/verification-sessions/$id\" target=\"_blank\">$id</a>";
  $name = $h($a->fullName) . ($a->legalName == $a->fullName ? '' : '<br>' . $h($a->legalName));
  $rows = [
    [t('Data Given'), $name, fmtDt(is_numeric($a->dob) ? $a->dob : 0), ''], // is_numeric check for admin without vKeyE
    [t('Stripe'), $h(nn($check->name)), nn($check->dob) ? fmtDt(strtotime($check->dob)) : '', $h(nn($check->status)) . ' ' . fmtDt(nn($check->at)) . "<br>$link"],
  ];
  if ($err) $rows[] = ['<b class="err">ERROR</b>', $h($err), '', $h(nn($check->code))];

  $lines = '';
  foreach ($rows as list ($head, $name, $dob, $status)) $lines .= "<tr><th>$head</th><td>$name</td><td>$dob</td><td>$status</td></tr>\n";
  return <<< EOF
    <table>
    <tr><th>SSN CHECK</th><th>Name</th><th>BDate</th><th>Stripe check</th></tr>
    $lines
    </table>
EOF;
}

/**
 * Redo all the stats
 * @param int $keepUpto: date of last valid stats records (redo all subsequent dates)
 */
function fixStats() {
  /*
    db\q('TRUNCATE r_stats');
    f('cr.cttyStats', -1);
  */
}


// MEMBER LIST: SELECT fullName, city FROM users WHERE (zip LIKE '010%' OR zip LIKE '013%') AND NOT (flags&(1<<6)) AND NOT (flags&(1<<9)) ORDER BY city, fullName

/**
 * Read and parse an updated list of financial institution routing numbers into the r_banks table.
 * Download from http://www.fededirectory.frb.org/agreement.cfm
 * branch is o (main office) or B (branch)
 * type is 0=fed bank 1=use routing 2=use newRouting
 include_once R_ROOT . '/admin/admin.inc';
 f('a.getBanks');
*/
function getBanks() {
  return; // seldom used (and move SQL name fixes here? see misc/pre-git-changes.log)
  $fieldNames = 'route branch fedRoute type modified newRoute name address city state zip phone status view';
  $lens = ray('9 1 9 1 6 9 36 36 20 2 9 10 1 1'); // also 5 chars of filler at end
  $fields = array_combine(ray($fieldNames), $lens);
  db\q('TRUNCATE r_banks');
  
  $s = explode("\n", file_get_contents(R_ROOT . '/misc/FedACHdir.txt'));
  foreach ($s as $line) {
    if (!$line) continue; // handle possible blank line at end
    $i = 0;
    foreach ($fields as $field => $len) {
      $$field = substr($line, $i, $len);
      $i += $len;
    }
    $branch = $branch == 'B' ? 1 : 0;
    foreach (ray('name address city') as $field) $$field = ucwords(mb_strtolower(trim($$field)));
    db\insert('r_banks', compact(ray($fieldNames)), 'route');
  }
}

/**
 * Create a smaller photo to send to POS devices
 * CALLED ONLY FROM a\makeTestAccounts()!
 * @param acct $a: the account whose photo is to be shrunk
 * @param string $err: (RETURNED) the error message, if any
 * @return <success>
 include_once R_ROOT . '/admin/admin.inc';
 debug (f('a.photoFromFile', a('aaa'), $err));
 debug ($err);
 currently called only from a.makeTestAccounts()
*/
function photoFromFile($a, &$err = '') {
  if ($a->co) return !$err = 'tried to shrink a company photo';
  //  if ($a->hasPhoto('picture2')) return !$err = 'POS photo already exists';
  if ($a->photo) $err = 'POS photo already exists'; // not really an error
  $photoFlnm = R_ROOT . "/images/test-faces/$a->name.jpg";
  $img = u\alterImg(imagecreatefromjpeg($photoFlnm), R_PHOTO_WIDTH, R_PHOTO_HEIGHT);
  ob_start();
  imagejpeg($img, NULL, 50);
  $photo = ob_get_clean();
  //if (!$photo = u\fixPicture($photoFlnm, FACE_ASPECT, R_PIXEL_FACTOR / 2, FALSE, $err)) return FALSE;
  return $a->update(compact('photo'));
}

/**
 * Move a field out of data or secure and into its own field in users.
 * (call after reinstall)
 include_once R_ROOT . '/admin/admin.inc';
 f('a.moveFieldFrom', 'helper', 'data');
*/
function moveFieldFrom($field, $from = 'data') {
  $uids = db\q('SELECT uid FROM users WHERE uid<0 OR uid>:UID_CANON9')->fetchCol();
  foreach ($uids as $uid) {
    $a = r\acct($uid);
    $ray = $a->$from;
    $$field = nni($ray, $field); // not $$from[] because PHP attaches the index first
    if ($field = 'helper') {
      $$field = $$field ? r\acct($$field)->id : 0;
    }
    unset($ray[$field]);
    $$from = $ray;
    $a->update(compact($from, $field));
  }
}

/**
 * Move a field into data or secure in users.
 include_once R_ROOT . '/admin/admin.inc';
 f('a.moveFieldTo', 'question', 'secure');
*/
function moveFieldTo($field, $to = 'data') {
  $q = db\q("SELECT uid,$field FROM users WHERE uid<0 OR uid>:UID_CANON9");
  while ($row = $q->fetchAssoc()) {
    extract($row);
    $a = r\acct($uid);
    $v = $a->$to;
    $v += compact($field);
    $a->update($to, $v);
  }
}

/**
 * General purpose utility, usually called from eachAcct, as above.
 * For example:
 *    changeIt($a);
 include_once R_ROOT . '/admin/admin.inc';
 foreach (array(3201932, 3244519, 3350610, 3510402) as $one) {
 f('a.changeIt', $one);
 OR changeIt(a('aaa'));
 }
*/
function changeIt($a) {
  if ($a->bankAccount) $a->setRisk('hasBank');
  $a->setBit(4, FALSE);
}

/*
  function moveFieldsToHidden() {
  $q = db\q("SELECT uid FROM users WHERE uid<>0");
  $dataFields = [];
  $secureFields = ray('photoId pin bankAccount');
  while ($row = $q->fetchAssoc()) {
  extract($row);
  $a = r\acct($uid);
  if ($a->pin or $a->bankAccount) continue; // don't do this twice (and overwrite with nulls)!
  $data = $a->data;
  $secure = $a->secure;
  foreach ($dataFields as $k) $$k = @$data[$k];
  foreach ($secureFields as $k) $$k = @$secure[$k];
  $data = $secure = [];
  foreach (ray(DATA_FLDS) as $k) if (!is_null($a->$k)) $data[$k] = $a->$k;
  foreach (ray(SECURE_FLDS) as $k) if (!is_null($a->$k)) $secure[$k] = $a->$k;
///    debug($row + compact($dataFields, $secureFields, 'data', 'secure'));
  $a->update(compact($dataFields, $secureFields, 'data', 'secure'));
  }
  }
*/

/**
 * Make sure the very secure fields are encrypted with the admin's extra password.
 *//*
     function secureVery($a = '') {
     if (!r\acct()->admV) return; // don't bother if not super
     if ($a) {
     if ($vflds = just(VSECURE_FLDS, $a->secure)) return $a->update($vflds); // extra encryption
     } else {
     $q = db\q('SELECT uid FROM users WHERE :IS_OK');
     while ($row = $q->fetchAssoc()) secureVery(r\acct($row['uid']));
     }
     }*/

/**
 * Show sluggish accounts
 */
/*
  function showSlugs() {
  $q = f('db.q', 'SELECT u.uid, u.fullName, (SELECT created FROM r_txs WHERE payer=u.uid AND payee>0 AND payee<>26742000000002 ORDER BY created DESC LIMIT 1) AS lastUse, u.activated FROM users u WHERE u.uid>0  AND community=-26742000000001 ORDER BY lastUse, u.activated');
  while ($row = $q->fetchAssoc()) {
  extract($row);
  $a = a($uid);
  if ($a->ok) {
  $ray = [$a->fullName, f('u.fmtPhone', $a->phone), $a->email, @$lastUse ? f('u.fmtDate', $lastUse) : t('never'), '(' . f('u.fmtDate', @$activated) . ')'];
/** /    echo join("\t", $ray) . "\n";
  }
  }
  }
*/

/* // print iCards for all active members in the greater Greenfield ctty */
/* // be sure to chmod ...rcredits/temp to 777 before running this. */
/* function special() { */
/*   return; */
/*   eachX(function($x) { */
/*       foreach (ray('type payer payee goods flags taking amount payeeFor') as $k) $$k = $x->$k; */
/*       if ($payeeFor == 'contribution (percentage of past month receipts)' and ($payee < 0 or $payee == CGID)) { */
/*         foreach ([B_GIFT, B_CRUMBS] as $k) u\setBit($flags, $k); */
/*         $payee = CGID; */
/*       } elseif ($payeeFor == 'contribution of rounded-up payment change' and ($payee < 0 or $payee == CGID)) { */
/*         foreach ([B_GIFT, B_ROUNDUPS] as $k) u\setBit($flags, $k); */
/*         $payee = CGID; */
/*       } elseif ($payee == CGID and $payer > 0) { */
/*         foreach (ray('ontribution onation everses') as $k) if (strpos($payeeFor, $k)) { */
/*           if (strpos($payeeFor, 'everses')) u\setBit($flags, B_UNDOES); */
/*           if (strpos($payeeFor, 'eversed')) u\setBit($flags, B_UNDONE); */
/*           u\setBit($flags, B_GIFT); */
/*           if (strpos($payeeFor, 'onation (')) u\setBit($flags, B_RECURS); */
/*         } */
/*       } */
/*       if ($flags & u\bit(B_GIFT)) $x->update(compact(ray('flags payee'))); */
/*     }); */
/* } */

function showInactive() {
  $ctty = a('aaa')->community;
  $q = f('db.q', 'select uid from users where community=:ctty order by access', compact('ctty'));
  while ($row = $q->fetchAssoc()) {
    $a = a($row['uid']);
    if ($a->slave) continue;
    $dt = f('u.fmtDate', $a->access);
    $ok = $a->ok ? '(member)' : '';
/**/ echo "$a->phone\t$a->fullName\t$dt\t$ok\n";
  }
}

function cardLink($link, $make = FALSE) {return spinLink("/print-rcard/$make/$link", t('Card'), '', 'primary', 'xs', w\away());}
function photoLink($recrop = 0) {return spinLink("/settings/photo/recrop=$recrop", $recrop ? t('Recrop Photo') : t('Photo'), '', 'primary', 'xs');}

function nextMember($id = 0) {
  $members = db\col('uid', 'users', ':IS_OK AND NOT :IS_CO AND activated<1486098000 ORDER BY community, uid');
  $i = $id ? array_search($id, $members) : -1;
  return nni($members, $i + 1);
}

/**
 * Return statistics about member donations for members signed up after a certain date.
 * This function is currently called only from a PHP window.
 */
function donationTrend($co = FALSE, $since = NULL) {
  u\setDft($since, now() - YEAR_SECS);
  $co = $co ? 'u.:IS_CO' : 'NOT u.:IS_CO';
  $where = "$co AND u.:IS_OK AND u.created>:since";
  
  $sql =<<< X
    SELECT AVG(g.amount*perYear(period, periods)) AS regular
    FROM tx_timed g LEFT JOIN users u ON u.uid=g.from
    WHERE g.action=:ACT_PAY AND g.to=:CGID AND $where
X;
  $subs = compact('since');
  $res = db\q($sql, $subs)->fetchAssoc();
  
  $sql = "SELECT AVG(u.:IS_ROUNDUP) AS roundupRatio, AVG(u.crumbs) AS crumbs FROM users u WHERE $where";
  $res += db\q($sql, $subs)->fetchAssoc();
  
  $accts = db\count('users u', $where, $subs);
  
  $sql = "SELECT SUM(amt) AS txTotal, COUNT(*) AS txCount, AVG(amt%1) AS cents FROM txs_prime t JOIN users u ON u.uid=uid1 WHERE $where";
  $res += db\q($sql, $subs)->fetchAssoc();

  return $res + compact(ray('accts txCount txTotal'));
}

/**
 * Export solar1 data to SMT
 */
function toSMT() {
  $q = db\q('SELECT * FROM users WHERE uid>:UID_CANON9');
  $hdrDone = FALSE;

  while ($row = $q->fetchAssoc()) {
    extract(just('uid', $row));
    $a = r\acct($uid);
    if ($a->closed) continue;
    foreach (ray('isSavings fullName postalAddr tenure owns partnerInfo created notes') as $k) $$k = $a->$k;
    if (!$partnerInfo) continue;

    if (!$a->hasBank) continue;
    list ($routing, $bankAccount) = u\parseBankAccount($a->bankAccount);
    if (empty($bankAccount)) continue;
    
    u\setDft($smtid, 0); // for testing
    u\setDft($noContract, 0); // for testing
    
    $notes = strtr($notes, ["\r" => '', "\n" => '']);
    $nameOnBankAcct = $fullName;
    list ($billingAddress, $billingCity, $billingState, $billingZip) = u\parseAddr($postalAddr);
    $project = NULL; // null out previous value
    extract($partnerInfo ?: []);
    u\setDft($project, $source == 'solar1' ? 'ssps' : 'cooppower');
    $cgAccount = $a->member ? $a->mainQid : '';
    $phone = u\fmtPhone($phone, '-');
    $out = compact(ray('smtid pid project fullName orgName m_company m_number cgAccount phone email address city state zip tenure owns routing bankAccount isSavings nameOnBankAcct billingAddress billingCity billingState billingZip noContract created notes'));
///  if ($a->member and $bad = db\get('uid', 'users', "fullName='$a->fullName' AND NOT :IS_MEMBER")) debug("maybe delete $bad ($a->uid is good) -- $a->fullName");
    if (!$hdrDone) {
      u\startDown('solar1-export-' . fmtDt(now(), 'Ymd'));
      u\csv(array_keys($out), "\t");
      $hdrDone = TRUE;
    }
    u\csv(array_values($out), "\t");
  }
  if (!$hdrDone) return w\go('/sadmin/panel', t('nothing to send to SMT'));
  exit();
}

/**
 * Export a list of major donors, prioritized by probable donation size.
 */
function majorDonors() {
  $q = db\q('SELECT uid FROM users WHERE :IS_OK AND :MASTER AND uid>:UID_CANON9');
  $hdrDone = FALSE;

  while ($row = $q->fetchAssoc()) {
    extract(just('uid', $row));
    $a = r\acct($uid);
    $out = $a->majorInfo();
    if (!$hdrDone) {
      u\startDown('major-donors-' . fmtDt(now(), 'Ymd'));
      u\csv(array_keys($out), "\t");
      $hdrDone = TRUE;
    }
    u\csv(array_values($out), "\t");
  }
  if (!$hdrDone) return w\go('', t('no active users'));
  exit();
}

/**
 * Move customer transactions to a subsidiary company. (used 9/2020 for Co-op Power subsidiaries)
 * @param string $coQid: the main company's QID
 * @param string $custQids: space-delimited list of customer's QIDs to move txs and invoices from coQid to co2Qid
 * @param string $co2Qid: the subsidiary company's QID
 */
function moveTxsToSubco($coQid, $custQids, $co2Qid) {
  $coA = r\acct($coQid); $coid = $coA->id;
  $co2A = r\acct($co2Qid); $co2id = $co2A->id;
  foreach (ray($custQids) as $qid) {
    if (!$a = r\acct($qid)) continue;
    $uids[] = $uid = $a->id;
    $xids = db\col('xid', 'txs', ':uid IN (uid1, uid2) AND :coid IN (uid1, uid2)', compact(ray('uid coid')));
    if (!$xids) continue;
    $tableFlds = ray('tx_entries_all:uid agentUid, tx_hdrs_all:actorId actorAgentId, tx_disputes_all:uid agentUid');
    $subs = compact(ray('coid co2id xids'));
    foreach ($tableFlds as $tnm => $flds) {
      list ($f1, $f2) = ray($flds);
      db\q("UPDATE $tnm SET $f1=:co2id, $f2=IF($f2=:coid, :co2id, $f2) WHERE $f1=:coid AND xid IN (:xids)", $subs);
    }
  }

  $subs = compact(ray('coid co2id uids'));
  db\q('UPDATE tx_requests SET payer=IF(payer=:coid, :co2id, payer), payee=IF(payee=:coid, :co2id, payee) WHERE :coid IN (payer, payee) AND (payer IN (:uids) OR payee IN (:uids))', $subs);
  db\q('UPDATE u_relations SET main=:co2id WHERE main=:coid AND other IN (:uids)', $subs);
}
  
/**
 * Calculate how much the CG system has saved local businesses in credit card fees, to date.
 * Call in code window with: d('a.ccFees');
 */
function ccFees() {
  $totals = <<< X
    SELECT SUM(IF(t.type=:E_PRIME, 1, 0)) AS cnt, SUM(t.amt) AS total 
    FROM txs t JOIN users u ON u.uid=t.uid2
    WHERE t.type IN (:E_PRIME, :E_AUX) AND u.:IS_CO
X;
  return u\fmtAmt(db\get('.1 * cnt + .02 * total', "($totals) xx"));
}

/**
 * Clone an account and return the clone.
 */
function cloneA($oldA) {
  $ray = justNOT('uid name pass ' . VSECURE_FLDS . ' ' . SECURE_FLDS . ' ' . PSECURE_FLDS, $oldA->account());
  
  $ray['fullName'] .= '2';
  foreach (ray(PSECURE_FLDS) as $k) $ray[$k] = $oldA->$k;
  $a = new r\Acct($ray);
  foreach (ray('u_photo u_company') as $tnm) {
    if ($ray = db\get('*', $tnm, ray('uid', $oldA->uid))) {
      $ray['uid'] = $a->uid;
      db\insert($tnm, $ray, 'uid');
    }
  }
  return $a;
}

/*
  to find orphaned customers

  eachA(function ($a) {
  $name = str_replace("'", "\\'", $a->fullName);
///  if ($reid = f('db.lookup', 'reid', 'u_relations', "other=0 AND data LIKE '%$name%' AND reid NOT IN(26742000000222, 26742000000216)")) debug("$reid $name $a->id");
  });
*/

/**
 * Compensate for checks inadvertently deposited twice (but not recorded): once on 2/26, once on 3/3.
 * Strategy: create txs2, tx_hdrs, and tx_entries records for the duplicate checks, but with xids 1000 more than 
 * originally. Start with the highest xid so new transactions don't get interspersed. Date should be 2/27. Purpose is
 *  "from bank - duplicate of #xxx (combined human and bank error)".
 * We need to be careful not to combine these with other deposits.
 * Reconnect any disconnected bank account first (and undo it afterwards).
 
   $xids = '133819,133820,133831,133832,133833,133834,133835,133846,133847,133848,133849,133875,133876,133904,133905,133906,133907,133908,133909';
   $q = db\q("SELECT uid2,amt,xid from txs WHERE xid IN($xids)");
   $DBTX = \db_transaction();
   while ($row = $q->fetchAssoc()) {
     extract($row);
     bank20200312($uid2, $amt, $xid);
   }
   unset($DBTX);

  $map = [134573=>133819, 134574=>133820, 134575=>133831, 134576=>133832, 134577=>133833, 134578=>133834, 134579=>133835, 134580=>133846, 134581=>133847, 134582=>133848, 134583=>133849, 134584=>133875, 134585=>133876, 134586=>133904, 134587=>133905, 134588=>133906, 134589=>133907, 134590=>133908, 134591=>133909];
  
  foreach ($map as $newxid => $oldxid) {
    $xid = $oldxid + 1000;
    foreach (ray('tx_hdrs tx_entries txs2') as $tnm) {
/** /      debug("changing xid $newxid to $xid");
//      db\q("UPDATE $tnm SET xid=$xid WHERE xid=$newxid");
    }
  }
  
  $q = db\q('SELECT xid, for1 FROM txs WHERE xid BETWEEN 134819 AND 134909');
  while ($row = $q->fetchAssoc()) {
    extract($row);
/** /    if ($for1 != 'from bank') die($xid);
    $oldxid = $xid - 1000;
    $description = "from bank - duplicate of #$oldxid (combined human and bank error)";
    db\update('tx_entries', compact(ray('description xid')), 'xid');
  }
   
 */

/**
 * Add fiscal sponsorship fees
 */
/*
$xid = 999999;
$amt = db\get('amt', 'txs', 'xid=:xid AND type IN :E_PRIMES', compact('xid')) * .05;
$uid = db\get('uid2', 'txs', 'xid=:xid AND type IN :E_PRIMES', compact('xid'));
$rule = db\get('id', 'tx_rules', 'payee=:uid', compact('uid')); 

$id = db\insert('tx_entries', ray('xid entryType amount uid agentUid description cat rule', $xid, E_AUX, $amt, CGID, CGID, 'fiscal sponsorship fee (5%)', 1300, $rule));
db\insert('tx_entries', ray('id xid entryType amount uid agentUid description cat rule', -$id, $xid, E_AUX, -$amt, $uid , $uid , 'fiscal sponsorship fee (5%)', 1200, $rule));
*/ 

function clearCache() {foreach (ray('cache cache_bootstrap cache_form cache_menu sessions semaphore') as $table) db\q("TRUNCATE TABLE $table");}
