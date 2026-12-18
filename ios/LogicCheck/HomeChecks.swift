import Foundation

func runHomeChecks() {
    check(HomeCard.decode(HomeCard.defaultsRaw) == HomeCard.defaults, "home defaults round-trip")
    check(HomeCard.decode("today,bogus,glucose,today") == [.today, .glucose], "home decode drops unknown + repeats")
    check(HomeCard.decode("") == [], "home decode empty → no cards")
}
