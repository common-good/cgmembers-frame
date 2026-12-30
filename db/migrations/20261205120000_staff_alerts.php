<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

class StaffAlerts extends AbstractMigration {
  public function change() {
    $t = $this->table('staff_alerts', ray('id comment', TRUE, 'staff alerts recently sent, so repeats are counted instead of emailed'));

    $t->addColumn('hash', 'string', ray('length null comment', 32, FALSE, 'md5 of the recipient and the alert text'));
    $t->addColumn('email', 'string', ray('length null comment', 255, FALSE, 'where the alert was sent'));
    $t->addColumn('message', 'text', ray('null comment', FALSE, 'the alert text'));
    $t->addColumn('first', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time the alert was first seen (and emailed)'));
    $t->addColumn('last', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time the alert was last seen'));
    $t->addColumn('count', 'integer', ray('length null default comment', phx::INT_REGULAR, FALSE, 1, 'how many times the alert has been seen since first'));

    $t->addIndex(['hash'], ['unique' => TRUE]);
    $t->create();

    $this->table('people')->addColumn('geoFail', 'string', ray('length null after comment', 32, TRUE, 'longitude', 'md5 of the address that failed to geocode (not retried until the address changes)'))->update();
  }

}
