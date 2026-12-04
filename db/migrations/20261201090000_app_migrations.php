<?php
use Phinx\Migration\AbstractMigration;
use Phinx\Db\Adapter\MysqlAdapter as phx;

require_once __DIR__ . '/util.inc';

/**
 * A legacy app's device moves to the store app once: it asks for a one-time code (/api/migrate) and the store app trades it for a token (/cgpay/claim),
 * or, when the store app opened the legacy app itself, claims by the nonce it made.
 * That token reaches only the legacy device's account (app_tokens.onlyAcct).
 */
class AppMigrations extends AbstractMigration {
  public function change() {
    $t = $this->table('app_migrations', ray('id comment', TRUE, 'legacy app devices moving to the store app: one row per device, with the one-time code the store app claims'));
    $t->addColumn('uid', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'record ID of the member the legacy device signed in as (the agent)'));
    $t->addColumn('account', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'record ID of the account the legacy device acted for'));
    $t->addColumn('deviceHash', 'string', ray('length null comment', 64, FALSE, 'sha256 of the legacy deviceId, so each device moves once'));
    $t->addColumn('codeHash', 'string', ray('length null comment', 64, FALSE, 'sha256 of the latest one-time code (each request replaces it)'));
    $t->addColumn('nonceHash', 'string', ray('length null comment', 64, TRUE, 'sha256 of the nonce the store app made when it opened the legacy app itself (Android), so it can claim without a link'));
    $t->addColumn('mode', 'string', ray('length null comment', 255, FALSE, 'JSON of how the store app should start (locks, self-serve, owner-operated)'));
    $t->addColumn('created', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time of the first request'));
    $t->addColumn('expires', 'integer', ray('length null comment', phx::INT_BIG, FALSE, 'date/time the latest code stops working'));
    $t->addColumn('claimed', 'integer', ray('length null comment', phx::INT_BIG, TRUE, 'date/time the store app claimed the code (empty until then)'));
    $t->addIndex(['deviceHash'], ['unique' => TRUE]);
    $t->addIndex(['codeHash'], ['unique' => TRUE]);
    $t->addIndex(['nonceHash'], ['unique' => TRUE]);
    $t->create();

    $this->table('app_tokens')->addColumn('onlyAcct', 'integer', ray('length null after comment', phx::INT_BIG, TRUE, 'unlockedAt', 'record ID of the one account this token reaches (a legacy device moved to the store app), or empty'))->update();
  }
}
