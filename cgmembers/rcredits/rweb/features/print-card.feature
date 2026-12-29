Feature: Print a card
AS a member
I WANT to print my Common Good card only with my photo on it
SO sellers can see that the card is mine

Setup:
  Given members:
  | uid  | fullName | cardCode  | flags             |*
  | .ZZA | Abe One  | aA1aA1aA1 | ok,confirmed      |
  | .ZZC | Cor Pub  |           | ok,confirmed,co   |
  And these "u_relations":
  | main | other | permission |*
  | .ZZC | .ZZA  | manage     |

Rule: A card needs a photo

Scenario: A member without a photo is sent to add one
  Given the node app is off
  When member ".ZZA" visits "print-rcard"
  Then we redirect to "/settings/photo"
  And we say "error": "Please add your photo first. Then you can print your card."

Scenario: A company manager without a photo is told to add one
  Given the node app is off
  When member "C:A" visits "print-rcard"
  Then we redirect to "/dashboard"
  And we say "error": "The company card shows your own photo. Add it in your own account first."
