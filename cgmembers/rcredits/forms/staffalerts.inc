<?php
namespace CG\Web;

use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\DB as db;
use CG\Web as w;

/**
 * List the staff alerts seen in the past few days, with how often each has repeated, so staff can see open problems
 * (repeats are not emailed). Dismissing one forgets it: if it happens again, it is emailed again.
 */
function formStaffAlerts($form, &$sta) {
  $title = t('Staff Alerts');
  $subtext = t('<p>Alerts sent to staff recently. Each is emailed only the first time; repeats are counted here and listed in one email a day. An alert not seen for two days drops off. Dismiss an alert (check it and press the button) once its problem is fixed: if it happens again, it is emailed again.</p>');

  $rows = db\rows('id,email,message,first,last,count', 'staff_alerts', '1 ORDER BY last DESC');
  if (!$rows) return cgform(compact(ray('title subtext')) + ['list' => item(t('No recent staff alerts.'))]);

  $list = '<tr><th></th><th>' . join('</th><th>', ray(t('Alert,To,Seen,First,Last'))) . "</th></tr>\n";
  foreach ($rows as $row) {
    extract((array) $row);
    $list .= "<tr><td><input type=\"checkbox\" name=\"dismiss[]\" value=\"$id\"></td><td>" . join('</td><td>', [plain(strip_tags($message)), plain($email), $count, fmtDt($first, 'MM/dd HH:mm'), fmtDt($last, 'MM/dd HH:mm')]) . "</td></tr>\n";
  }
  $list = item("<table id=\"staffAlerts\">\n$list</table>");
  $submit = submit(t('Dismiss checked'));

  return cgform(compact(ray('title subtext list submit')), 'wider');
}

function formStaffAlerts_submit($form, &$sta) {
  if (!$ids = array_filter(array_map('intval', (array) nni($sta['input'], 'dismiss', [])))) return say(t('Nothing checked.'));
  db\q('DELETE FROM staff_alerts WHERE id IN (:ids)', compact('ids'));
  say(t('Alerts dismissed: %n', 'n', count($ids)));
}
