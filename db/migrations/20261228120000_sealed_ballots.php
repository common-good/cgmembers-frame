<?php

use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

/**
 * How people voted, without who: the node app encrypts each ballot and files it under a code that only it can work out from the voter
 * and question. No time and no serial number, because either could be matched with r_ballots, which says who voted.
 */
class SealedBallots extends AbstractMigration {
  public function change() {
    $t = $this->table('r_sealed_ballots', ['id' => FALSE, 'primary_key' => 'id', 'comment' => 'how each voter voted on a question (encrypted), without saying who']);

    $t->addColumn('id', 'string', ray('length null comment', 64, FALSE, 'code made from the question, the voter and the node app\'s secret'));
    $t->addColumn('question', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'question voted on'));
    $t->addColumn('votes', 'text', ray('length null comment', phx::TEXT_MEDIUM, FALSE, 'the votes on each option, encrypted by the node app'));

    $t->addIndex(['question']);

    $t->create();
  }

}
