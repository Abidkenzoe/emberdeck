package emberdeck

import (
	"chain"
	"strconv"
	"strings"
	"testing"
	"time"
)

func addr(name string) address { return chain.PackageAddress("gno.land/r/test/" + name) }

func setDay(d int64) {
	ctx := testing.GetContext()
	ctx.Time = time.Unix(d*86400+3600, 0)
	testing.SetContext(ctx)
}

func mustPanic(t *testing.T, what string, f func()) {
	t.Helper()
	defer func() {
		if recover() == nil {
			t.Fatalf("expected panic: %s", what)
		}
	}()
	f()
}

// The exact schedules quoted in the README.
func TestSchedulerTable(t *testing.T) {
	cases := []struct {
		grade     int
		intervals []int
		ease      int
	}{
		{5, []int{1, 6, 17, 48}, 280},
		{4, []int{1, 6, 15, 38, 95}, 250},
		{3, []int{1, 6, 12, 23}, 194},
	}
	for _, c := range cases {
		p, day := prog{}, int64(1000)
		for i, want := range c.intervals {
			p = schedule(p, c.grade, day)
			if p.interval != want || p.due != day+int64(want) || p.reps != i+1 {
				t.Fatalf("grade %d step %d: interval %d due %d reps %d, want %d",
					c.grade, i, p.interval, p.due, p.reps, want)
			}
			day = p.due
		}
		if p.ease != c.ease {
			t.Fatalf("grade %d ease %d, want %d", c.grade, p.ease, c.ease)
		}
	}
}

func TestSchedulerInvariants(t *testing.T) {
	// Ease stays caged and passing intervals never shrink, whatever
	// the grade sequence, over simulated years.
	for seed := 0; seed < 40; seed++ {
		p, day, lastPass := prog{}, int64(0), 0
		x := seed*7919 + 13
		for i := 0; i < 300; i++ {
			x = (x*1103515245 + 12345) % 2147483648
			if x < 0 {
				x = -x
			}
			g := x % 6
			p = schedule(p, g, day)
			if p.ease < easeMin || p.ease > easeMax {
				t.Fatalf("ease escaped: %d", p.ease)
			}
			if g >= 3 {
				if p.reps > 1 && p.interval < lastPass {
					t.Fatalf("interval shrank on a pass: %d < %d", p.interval, lastPass)
				}
				if p.interval > maxGap || p.due != day+int64(p.interval) {
					t.Fatalf("bad interval/due: %d %d", p.interval, p.due)
				}
				lastPass = p.interval
				day = p.due
			} else {
				if p.reps != 0 || p.interval != 0 || p.due != day {
					t.Fatalf("failure must reset and return today: %+v", p)
				}
				lastPass = 0
			}
		}
	}
	// Lapses and the leech flag: first-sight failure is not a lapse.
	p := schedule(prog{}, 0, 10)
	if p.lapses != 0 {
		t.Fatalf("first failure counted as lapse")
	}
	for i := 0; i < 4; i++ {
		p = schedule(p, 4, 10)    // pass
		p = schedule(p, 1, p.due) // forget it when due
	}
	if p.lapses != 4 || !strings.Contains(summary(p, p.due), "leech") {
		t.Fatalf("expected leech after 4 lapses: %+v", p)
	}
	if p.ease != easeMin {
		t.Fatalf("repeated failure should floor the ease, got %d", p.ease)
	}
}

func TestDeckFlowAndAuth(cur realm, t *testing.T) {
	setDay(20000)
	ana, ben := addr("ana"), addr("ben")
	testing.SetRealm(testing.NewUserRealm(ana))
	id := CreateDeck(cross(cur), "Bahasa basics", "Everyday Indonesian")
	c1 := AddCard(cross(cur), id, "terima kasih", "thank you")
	c2 := AddCard(cross(cur), id, "selamat pagi", "good morning")
	AddCard(cross(cur), id, "sampai jumpa", "see you later")

	testing.SetRealm(testing.NewUserRealm(ben))
	mustPanic(t, "non-owner add", func() { addCardAs(ben, id, "x", "y") })
	mustPanic(t, "non-owner edit", func() { editCard(ben, id, c1, "x", "y") })
	mustPanic(t, "non-owner delete card", func() { deleteCard(ben, id, c1) })
	mustPanic(t, "non-owner delete deck", func() { deleteDeck(ben, id) })
	mustPanic(t, "suggest before following", func() { suggest(ben, id, "air", "water") })

	// Suggestion round-trip.
	FollowDeck(cross(cur), id)
	tipID := SuggestCard(cross(cur), id, "air", "water")
	bad := SuggestCard(cross(cur), id, "spam", "spam")
	testing.SetRealm(testing.NewUserRealm(ana))
	mustPanic(t, "owner suggests", func() { suggest(ana, id, "a", "b") })
	if got := ReviewSuggestion(cross(cur), id, bad, false); got != 0 {
		t.Fatalf("rejected suggestion returned %d", got)
	}
	c4 := ReviewSuggestion(cross(cur), id, tipID, true)
	if c4 != 4 || liveCards(getDeck(id)) != 4 {
		t.Fatalf("approved suggestion should be card 4 of 4, got %d", c4)
	}

	// Two learners, one deck, schedules never touch.
	testing.SetRealm(testing.NewUserRealm(ana))
	Review(cross(cur), id, c1, 5)
	testing.SetRealm(testing.NewUserRealm(ben))
	Review(cross(cur), id, c1, 0) // blank: back today, for Ben only
	if DueCount(id, ana) != 3 || DueCount(id, ben) != 4 {
		t.Fatalf("due counts ana %d ben %d, want 3/4", DueCount(id, ana), DueCount(id, ben))
	}
	mustPanic(t, "grade 6", func() { review(ben, id, c2, 6) })
	testing.SetRealm(testing.NewUserRealm(ana))
	mustPanic(t, "cramming a card that is not due", func() { review(ana, id, c1, 5) })

	// Next day Ana's card returns; forecast sees it today, rest new.
	setDay(20001)
	if f := forecast(getDeck(id), ana, today()); f[0] != 4 {
		t.Fatalf("forecast today %d, want 4", f[0])
	}
	Review(cross(cur), id, c1, 4) // 6 days out
	if f := forecast(getDeck(id), ana, today()); f[0] != 3 || f[6] != 1 {
		t.Fatalf("forecast %v, want 3 today and 1 in 6 days", f)
	}
	if s := Render("stats/" + strconv.Itoa(id) + "/" + ana.String()); !strings.Contains(s, "retention 100%") {
		t.Fatalf("stats page wrong:\n%s", s)
	}
	if s := Render("study/" + strconv.Itoa(id) + "/" + ben.String()); !strings.Contains(s, "terima kasih") {
		t.Fatalf("study page missing due card:\n%s", s)
	}

	// Deletion: text goes, ids are never reused, queues skip it.
	DeleteCard(cross(cur), id, c2)
	if got := AddCard(cross(cur), id, "baru", "new"); got != 5 {
		t.Fatalf("card id reused: %d", got)
	}
	if strings.Contains(Render("deck/"+strconv.Itoa(id)), "selamat pagi") {
		t.Fatalf("deleted card still rendered")
	}
	DeleteDeck(cross(cur), id)
	mustPanic(t, "review in deleted deck", func() { review(ana, id, c1, 4) })
	if !strings.Contains(Render("deck/"+strconv.Itoa(id)), "No such deck") {
		t.Fatalf("deleted deck still renders")
	}
}

func TestLimitsAndEscaping(cur realm, t *testing.T) {
	setDay(21000)
	owner := addr("limits")
	testing.SetRealm(testing.NewUserRealm(owner))
	mustPanic(t, "empty title", func() { createDeck(owner, "  ", "") })
	mustPanic(t, "long title", func() { createDeck(owner, strings.Repeat("x", MaxTitle+1), "") })
	id := CreateDeck(cross(cur), "Pipes | and <tags>", "line\nbreak")
	mustPanic(t, "long front", func() { addCardAs(owner, id, strings.Repeat("x", MaxFront+1), "b") })
	mustPanic(t, "long back", func() { addCardAs(owner, id, "f", strings.Repeat("x", MaxBack+1)) })
	AddCard(cross(cur), id, "a|b", "<script>")
	page := Render("deck/" + strconv.Itoa(id))
	if strings.Contains(page, "<script>") || strings.Contains(page, "a|b") {
		t.Fatalf("user text not escaped:\n%s", page)
	}
	for liveCards(getDeck(id)) < MaxCardsPerDeck {
		AddCard(cross(cur), id, "f", "b")
	}
	mustPanic(t, "card limit", func() { addCardAs(owner, id, "f", "b") })

	many := addr("manydecks")
	testing.SetRealm(testing.NewUserRealm(many))
	for i := 0; i < MaxDecksPerOwner; i++ {
		CreateDeck(cross(cur), "d", "")
	}
	mustPanic(t, "deck limit", func() { createDeck(many, "one too many", "") })
	if !strings.Contains(Render(""), "Emberdeck") || !strings.Contains(Render("help"), "leech") {
		t.Fatalf("home/help render broken")
	}
}
