Feature: IRS SSN Check
AS an administrator
I WANT to have the IRS check the SSNs of members paid through Common Good before the IRS checked them at signup
SO the 1099-K forms we file carry correct SSNs

Setup:
  Given members:
  | uid  | fullName | flags              | federalId | activated |*
  | .ZZA | Abe One  | ok,confirmed,admin | 001010001 | %now-2y   |
  | .ZZB | Bea Two  | ok,confirmed       | 001010002 | %now-2y   |
  | .ZZC | Cor Pub  | ok,confirmed,co    | 001010003 | %now-2y   |
  | .ZZD | Dee Four | ok,confirmed       | 001010004 | %now-2y   |
  | .ZZE | Eve Five | ok,confirmed       | 001010005 | %now-2y   |
  And these "admins":
  | uid  | vKeyE     | can           |*
  | .ZZA | DEV_VKEYE | v,ten99,panel |
  And these "txs":
  | xid | created   | amount | payer | payee | purpose |*
  |   1 | %today-9d |    100 | .ZZA  | .ZZB  | food    |
  |   2 | %today-8d |    100 | .ZZA  | .ZZC  | food    |
  |   3 | %today-7d |    100 | .ZZA  | .ZZD  | food    |
  And the IRS said 0 for member ".ZZD"
# Bea was paid and not checked; Citre is a company; the IRS checked Dee; nobody paid Eve.

Scenario: An admin sees how many members are not yet checked
  Given member ".ZZA" scans admin card "DEV_VKEYPW"
  When member ".ZZA" visits page "sadmin/irs-tin"
  Then we show "IRS SSN Check" with:
  | whose SSN the IRS has not checked yet (1) |
  | TIN Matching is OFF (no IRS Client ID) |

Scenario: An admin queues the members not yet checked for the IRS API
  Given member ".ZZA" scans admin card "DEV_VKEYPW"
  When member ".ZZA" completes form "sadmin/irs-tin" with values:
  | op    |*
  | queue |
  Then we say "status": "Queued for the IRS API: 1. The node app sends them in its daily run."
  And the node app gets a TIN check for member ".ZZB" with SSN "001010002" and name "Bea Two"
