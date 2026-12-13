package emberdeck

import (
	"chain"
	"strconv"
	"testing"
	"time"
)

func TestLocalDemo(cur realm, t *testing.T) {
	ctx := testing.GetContext()
	ctx.Time = time.Unix(20435*86400+3600, 0)
	testing.SetContext(ctx)
	me := chain.PackageAddress("gno.land/r/test/learner")
	testing.SetRealm(testing.NewUserRealm(me))
	id := CreateDeck(cross(cur), "Bahasa basics", "Everyday Indonesian")
	cards := [][2]string{
		{"terima kasih", "thank you"},
		{"selamat pagi", "good morning"},
		{"sampai jumpa", "see you later"},
		{"air", "water"},
		{"besok", "tomorrow"},
	}
	for _, c := range cards {
		AddCard(cross(cur), id, c[0], c[1])
	}
	println("=== LOCAL DEMO — NOT THE LIVE TESTNET ===")
	println(Render(""))
	println(Render("deck/" + strconv.Itoa(id)))
	println(Render("study/" + strconv.Itoa(id) + "/" + me.String()))
	println("Review card 1, grade 5:", Review(cross(cur), id, 1, 5))
	println("Review card 2, grade 3:", Review(cross(cur), id, 2, 3))
	println("Review card 3, grade 0:", Review(cross(cur), id, 3, 0))
	println(Render("study/" + strconv.Itoa(id) + "/" + me.String()))
	println(Render("stats/" + strconv.Itoa(id) + "/" + me.String()))
}
