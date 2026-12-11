package pact

import (
	"chain"
	"chain/banker"
	"chain/runtime"
	"strconv"
	"strings"
	"testing"
	"time"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

const (
	pkgPath = "gno.land/r/demo/pact/v0"
	stake   = int64(2000000) // 2 GNOT
)

var (
	alice = testutils.TestAddress("alice")
	bob   = testutils.TestAddress("bob")
	carol = testutils.TestAddress("carol")
	dave  = testutils.TestAddress("dave")
	eve   = testutils.TestAddress("eve")

	realmAddr = chain.PackageAddress(pkgPath)
)

func ugnot(n int64) chain.Coins { return chain.Coins{{"ugnot", n}} }

func balance(a address) int64 {
	return banker.NewReadonlyBanker().GetCoin(a, "ugnot")
}

// act and pay return the direct caller for the next call. testing.SetRealm only
// affects the frame that calls it, so tests wrap them: testing.SetRealm(act(bob)).

// act is a call with no coins attached.
func act(who address) runtime.Realm {
	testing.SetOriginSend(nil)
	return testing.NewUserRealm(who)
}

// pay is a call attaching amount. It mimics the chain by crediting those coins
// to the realm.
func pay(who address, amount int64) runtime.Realm {
	testing.SetOriginSend(ugnot(amount))
	testing.IssueCoins(realmAddr, ugnot(amount))
	return testing.NewUserRealm(who)
}

func invite(addrs ...address) string {
	s := []string{}
	for _, a := range addrs {
		s = append(s, a.String())
	}
	return strings.Join(s, ",")
}

// Most tests start the same way: alice pays and creates a group inviting bob,
// carol and dave. Joining lasts 60 minutes, the habit 120.

func now() int64 { return time.Now().Unix() }

// 12 blocks of 5s = 1 minute.
func skipMinutes(n int64) { testing.SkipHeights(n * 12) }

func TestCreateAndJoin(cur realm, t *testing.T) {
	testing.SetRealm(pay(alice, stake))
	id := CreateGroup(cross(cur), "Morning run", invite(bob, carol, dave), 60, 60, 2, 1)
	g := mustGroup(id)
	uassert.Equal(t, stake, g.pot())
	uassert.Equal(t, statusOpen, g.status(now()))

	testing.SetRealm(pay(bob, stake))
	Join(cross(cur), id)
	testing.SetRealm(pay(carol, stake))
	Join(cross(cur), id)

	uassert.Equal(t, 3, g.joinedCount())
	uassert.Equal(t, 3*stake, g.pot())

	skipMinutes(61)
	uassert.Equal(t, statusActive, g.status(now()))
	skipMinutes(119)
	uassert.Equal(t, statusClosing, g.status(now()))
	skipMinutes(1)
	uassert.Equal(t, statusEnded, g.status(now()))
}

func TestCreateRejectsBadInput(cur realm, t *testing.T) {
	friends := invite(bob, carol)
	cases := []struct {
		want     string
		amount   int64
		name     string
		invitees string
		join     int64
		round    int64
		rounds   int
		window   int64
	}{
		{"name must be", stake, "  ", friends, 60, 60, 1, 0},
		{"name must be", stake, strings.Repeat("x", 51), friends, 60, 60, 1, 0},
		{"stake must be", minStake - 1, "run", friends, 60, 60, 1, 0},
		{"stake must be", maxStake + 1, "run", friends, 60, 60, 1, 0},
		{"joinMinutes", stake, "run", friends, 0, 60, 1, 0},
		{"joinMinutes", stake, "run", friends, maxJoinMinutes + 1, 60, 1, 0},
		{"roundMinutes", stake, "run", friends, 60, 0, 1, 0},
		{"roundMinutes", stake, "run", friends, 60, maxRoundMinutes + 1, 1, 0},
		{"rounds must be", stake, "run", friends, 60, 60, 0, 0},
		{"rounds must be", stake, "run", friends, 60, 60, maxRounds + 1, 0},
		{"disputeMinutes", stake, "run", friends, 60, 60, 1, -1},
		{"disputeMinutes", stake, "run", friends, 60, 60, 1, maxDisputeMinutes + 1},
		{"invalid invitee", stake, "run", "bob,carol", 60, 60, 1, 0},
		{"invalid invitee", stake, "run", "", 60, 60, 1, 0},
		{"invite at least", stake, "run", invite(bob), 60, 60, 1, 0},
		{"listed twice", stake, "run", invite(bob, bob), 60, 60, 1, 0},
		{"listed twice", stake, "run", invite(alice, bob), 60, 60, 1, 0},
	}
	before := lastID
	for _, c := range cases {
		testing.SetRealm(pay(alice, c.amount))
		uassert.AbortsContains(t, cur, c.want, func() {
			CreateGroup(cross(cur), c.name, c.invitees, c.join, c.round, c.rounds, c.window)
		})
	}

	many := []address{}
	for i := 0; i < maxMembers; i++ {
		many = append(many, testutils.TestAddress("m"+string(rune('a'+i))))
	}
	testing.SetRealm(pay(alice, stake))
	uassert.AbortsContains(t, cur, "at most", func() {
		CreateGroup(cross(cur), "run", invite(many...), 60, 60, 1, 0)
	})
	uassert.Equal(t, before, lastID)
}

func TestJoinRules(cur realm, t *testing.T) {
	testing.SetRealm(pay(alice, stake))
	id := CreateGroup(cross(cur), "Morning run", invite(bob, carol, dave), 60, 60, 2, 1)

	testing.SetRealm(pay(eve, stake))
	uassert.AbortsContains(t, cur, "not invited", func() { Join(cross(cur), id) })

	testing.SetRealm(pay(alice, stake))
	uassert.AbortsContains(t, cur, "already joined", func() { Join(cross(cur), id) })

	testing.SetRealm(pay(bob, stake-1))
	uassert.AbortsContains(t, cur, "send exactly", func() { Join(cross(cur), id) })
	testing.SetRealm(pay(bob, stake+1))
	uassert.AbortsContains(t, cur, "send exactly", func() { Join(cross(cur), id) })

	testing.SetRealm(act(bob))
	uassert.AbortsContains(t, cur, "send your stake", func() { Join(cross(cur), id) })

	testing.SetOriginSend(chain.Coins{{"foo", stake}})
	uassert.AbortsContains(t, cur, "send your stake", func() { Join(cross(cur), id) })

	testing.SetRealm(pay(bob, stake))
	uassert.AbortsContains(t, cur, "no such group", func() { Join(cross(cur), 9999) })

	skipMinutes(61)
	testing.SetRealm(pay(bob, stake))
	uassert.AbortsContains(t, cur, "joining is closed", func() { Join(cross(cur), id) })

	uassert.Equal(t, 1, mustGroup(id).joinedCount())
}

// A contract in the middle could report coins it never forwarded, so only a
// direct wallet call may stake.
func TestOtherRealmCannotStake(cur realm, t *testing.T) {
	testing.SetRealm(pay(alice, stake))
	id := CreateGroup(cross(cur), "Morning run", invite(bob, carol, dave), 60, 60, 2, 1)
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/demo/attacker"))
	testing.SetOriginSend(ugnot(stake))

	uassert.AbortsContains(t, cur, "directly from your wallet", func() { Join(cross(cur), id) })
	uassert.AbortsContains(t, cur, "directly from your wallet", func() {
		CreateGroup(cross(cur), "run", invite(bob, carol), 60, 60, 1, 0)
	})
}

func TestRefundWhenGroupFails(cur realm, t *testing.T) {
	testing.SetRealm(pay(alice, stake))
	id := CreateGroup(cross(cur), "Morning run", invite(bob, carol, dave), 60, 60, 2, 1)
	testing.SetRealm(pay(bob, stake))
	Join(cross(cur), id) // only 2 of the 3 needed

	testing.SetRealm(act(alice))
	uassert.AbortsContains(t, cur, "refunds only open", func() { Refund(cross(cur), id) })

	skipMinutes(61)
	g := mustGroup(id)
	uassert.Equal(t, statusFailed, g.status(now()))

	testing.SetRealm(act(carol)) // invited but never staked
	uassert.AbortsContains(t, cur, "no stake", func() { Refund(cross(cur), id) })
	testing.SetRealm(act(eve))
	uassert.AbortsContains(t, cur, "no stake", func() { Refund(cross(cur), id) })

	testing.SetRealm(testing.NewUserRealm(alice))
	testing.SetOriginSend(ugnot(1))
	uassert.AbortsContains(t, cur, "do not send coins with this call", func() { Refund(cross(cur), id) })

	aliceBefore, realmBefore := balance(alice), balance(realmAddr)
	testing.SetRealm(act(alice))
	Refund(cross(cur), id)
	uassert.Equal(t, aliceBefore+stake, balance(alice))
	uassert.Equal(t, realmBefore-stake, balance(realmAddr))
	uassert.Equal(t, stake, g.pot()) // bob's is still held

	uassert.AbortsContains(t, cur, "already refunded", func() { Refund(cross(cur), id) })
	uassert.Equal(t, aliceBefore+stake, balance(alice))

	bobBefore := balance(bob)
	testing.SetRealm(act(bob))
	Refund(cross(cur), id)
	uassert.Equal(t, bobBefore+stake, balance(bob))
	uassert.Equal(t, int64(0), g.pot())
}

func TestNoRefundOnceStarted(cur realm, t *testing.T) {
	testing.SetRealm(pay(alice, stake))
	id := CreateGroup(cross(cur), "Morning run", invite(bob, carol, dave), 60, 60, 2, 1)
	testing.SetRealm(pay(bob, stake))
	Join(cross(cur), id)
	testing.SetRealm(pay(carol, stake))
	Join(cross(cur), id)

	skipMinutes(61)
	testing.SetRealm(act(alice))
	uassert.AbortsContains(t, cur, "refunds only open", func() { Refund(cross(cur), id) })
	skipMinutes(500)
	uassert.AbortsContains(t, cur, "refunds only open", func() { Refund(cross(cur), id) })
}

func TestRender(cur realm, t *testing.T) {
	testing.SetRealm(pay(alice, 1500000))
	id := CreateGroup(cross(cur), "[click](http://evil) <b>", invite(bob, carol), 60, 60, 1, 0)

	home := Render("")
	uassert.True(t, strings.Contains(home, "pot 1.5 GNOT"))
	uassert.False(t, strings.Contains(home, "[click](http://evil)"))

	page := Render(strconv.Itoa(id))
	uassert.True(t, strings.Contains(page, bob.String()+" · invited"))
	uassert.True(t, strings.Contains(page, alice.String()+" · staked"))
	uassert.False(t, strings.Contains(page, "<b>"))

	uassert.Equal(t, "# Group not found\n", Render("424242"))
	uassert.Equal(t, "# Group not found\n", Render("abc"))
}

func TestFormatGNOT(t *testing.T) {
	uassert.Equal(t, "0 GNOT", formatGNOT(0))
	uassert.Equal(t, "0.1 GNOT", formatGNOT(100000))
	uassert.Equal(t, "2 GNOT", formatGNOT(2000000))
	uassert.Equal(t, "2.000001 GNOT", formatGNOT(2000001))
}
