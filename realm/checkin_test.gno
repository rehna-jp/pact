package pact

import (
	"strconv"
	"strings"
	"testing"

	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

// startGroup returns an active group of alice, bob, carol and (if four) dave,
// with 3 rounds of 10 minutes and a 5 minute dispute window. dave is always
// invited.
func startGroup(cur realm, four bool) int {
	testing.SetRealm(pay(alice, stake))
	id := CreateGroup(cross(cur), "Morning run", invite(bob, carol, dave), 60, 10, 3, 5)
	testing.SetRealm(pay(bob, stake))
	Join(cross(cur), id)
	testing.SetRealm(pay(carol, stake))
	Join(cross(cur), id)
	if four {
		testing.SetRealm(pay(dave, stake))
		Join(cross(cur), id)
	}
	skipMinutes(60)
	return id
}

func state(id int, who address, round int) string {
	g := mustGroup(id)
	return g.checkinState(g.find(who).checkinFor(round), now())
}

func TestCheckInOncePerRound(cur realm, t *testing.T) {
	id := startGroup(cur, false)

	testing.SetRealm(act(alice))
	CheckIn(cross(cur), id, "  ran 3km  ")
	uassert.AbortsContains(t, cur, "already checked in", func() { CheckIn(cross(cur), id, "again") })
	uassert.Equal(t, "ran 3km", mustGroup(id).find(alice).checkinFor(1).proof)

	skipMinutes(10)
	CheckIn(cross(cur), id, "day two")
	uassert.True(t, mustGroup(id).find(alice).checkinFor(2) != nil)
}

func TestCheckInRules(cur realm, t *testing.T) {
	testing.SetRealm(pay(alice, stake))
	early := CreateGroup(cross(cur), "Early", invite(bob, carol), 60, 10, 3, 5)
	testing.SetRealm(act(alice))
	uassert.AbortsContains(t, cur, "only open while", func() { CheckIn(cross(cur), early, "x") })

	id := startGroup(cur, false)
	testing.SetRealm(act(dave)) // invited, never staked
	uassert.AbortsContains(t, cur, "only members who staked", func() { CheckIn(cross(cur), id, "x") })
	testing.SetRealm(act(eve))
	uassert.AbortsContains(t, cur, "only members who staked", func() { CheckIn(cross(cur), id, "x") })

	testing.SetRealm(act(alice))
	uassert.AbortsContains(t, cur, "proof must be", func() { CheckIn(cross(cur), id, "   ") })
	uassert.AbortsContains(t, cur, "proof must be", func() {
		CheckIn(cross(cur), id, strings.Repeat("x", maxProofLen+1))
	})
	testing.SetOriginSend(ugnot(1))
	uassert.AbortsContains(t, cur, "do not send coins", func() { CheckIn(cross(cur), id, "x") })

	skipMinutes(30) // all three rounds over
	testing.SetRealm(act(alice))
	uassert.AbortsContains(t, cur, "only open while", func() { CheckIn(cross(cur), id, "late") })
}

func TestCountsWhenNobodyDisputes(cur realm, t *testing.T) {
	id := startGroup(cur, false)
	testing.SetRealm(act(alice))
	CheckIn(cross(cur), id, "ran")
	uassert.Equal(t, checkinOpen, state(id, alice, 1))
	skipMinutes(5)
	uassert.Equal(t, checkinCounted, state(id, alice, 1))

	testing.SetRealm(act(bob))
	uassert.AbortsContains(t, cur, "window has closed", func() { Dispute(cross(cur), id, alice, 1) })
}

// Three members: both others must vote against.
func TestRejectNeedsTwoThirds(cur realm, t *testing.T) {
	id := startGroup(cur, false)
	testing.SetRealm(act(alice))
	CheckIn(cross(cur), id, "ran")
	urequire.Equal(t, 2, mustGroup(id).votesToReject())

	testing.SetRealm(act(bob))
	Dispute(cross(cur), id, alice, 1)
	uassert.AbortsContains(t, cur, "already disputed", func() { Dispute(cross(cur), id, alice, 1) })
	uassert.Equal(t, checkinOpen, state(id, alice, 1))

	testing.SetRealm(act(carol))
	Dispute(cross(cur), id, alice, 1)
	uassert.Equal(t, checkinRejected, state(id, alice, 1))

	// Rejected stays rejected, and the round cannot be redone.
	skipMinutes(5)
	uassert.Equal(t, checkinRejected, state(id, alice, 1))
	testing.SetRealm(act(alice))
	uassert.AbortsContains(t, cur, "already checked in", func() { CheckIn(cross(cur), id, "redo") })
}

func TestOneVoteShortStillCounts(cur realm, t *testing.T) {
	id := startGroup(cur, false)
	testing.SetRealm(act(alice))
	CheckIn(cross(cur), id, "ran")
	testing.SetRealm(act(bob))
	Dispute(cross(cur), id, alice, 1)
	skipMinutes(5)
	uassert.Equal(t, checkinCounted, state(id, alice, 1))
}

func TestVotesToRejectBySize(t *testing.T) {
	want := []int{2, 2, 3, 4, 4, 5, 6, 6} // 3 to 10 members
	for i, w := range want {
		g := &group{}
		for j := 0; j < i+3; j++ {
			g.members = append(g.members, &member{joined: true})
		}
		g.members = append(g.members, &member{}) // an invitee who never staked
		uassert.Equal(t, w, g.votesToReject(), strconv.Itoa(i+3)+" members")
	}
}

func TestDisputeRules(cur realm, t *testing.T) {
	id := startGroup(cur, false)
	testing.SetRealm(act(alice))
	CheckIn(cross(cur), id, "ran")

	uassert.AbortsContains(t, cur, "your own", func() { Dispute(cross(cur), id, alice, 1) })
	testing.SetRealm(act(dave))
	uassert.AbortsContains(t, cur, "only members who staked", func() { Dispute(cross(cur), id, alice, 1) })
	testing.SetRealm(act(eve))
	uassert.AbortsContains(t, cur, "only members who staked", func() { Dispute(cross(cur), id, alice, 1) })

	testing.SetRealm(act(bob))
	uassert.AbortsContains(t, cur, "not in this group", func() { Dispute(cross(cur), id, eve, 1) })
	uassert.AbortsContains(t, cur, "no check-in", func() { Dispute(cross(cur), id, carol, 1) })
	uassert.AbortsContains(t, cur, "no check-in", func() { Dispute(cross(cur), id, alice, 2) })
}

// A check-in made just before the end can still be disputed after it.
func TestLastRoundDisputes(cur realm, t *testing.T) {
	id := startGroup(cur, true)
	skipMinutes(29)
	testing.SetRealm(act(alice))
	CheckIn(cross(cur), id, "last one")
	skipMinutes(2)
	uassert.Equal(t, statusClosing, mustGroup(id).status(now()))

	for _, who := range []address{bob, carol} {
		testing.SetRealm(act(who))
		Dispute(cross(cur), id, alice, 3)
	}
	uassert.Equal(t, checkinRejected, state(id, alice, 3))
	testing.SetRealm(act(dave))
	uassert.AbortsContains(t, cur, "already rejected", func() { Dispute(cross(cur), id, alice, 3) })

	skipMinutes(3)
	uassert.Equal(t, statusClosing, mustGroup(id).status(now()))
	skipMinutes(1)
	uassert.Equal(t, statusEnded, mustGroup(id).status(now()))
}

func TestDefaultWindowIsOneDay(cur realm, t *testing.T) {
	testing.SetRealm(pay(alice, stake))
	id := CreateGroup(cross(cur), "Daily", invite(bob, carol), 60, 1440, 7, 0)
	g := mustGroup(id)
	uassert.Equal(t, int64(86400), g.window)
	uassert.True(t, strings.Contains(Render(strconv.Itoa(id)), "Dispute window: 1 day"))
}

func TestRenderCheckins(cur realm, t *testing.T) {
	id := startGroup(cur, false)
	testing.SetRealm(act(alice))
	CheckIn(cross(cur), id, "[win](http://evil) <b>")

	for _, path := range []string{strconv.Itoa(id), strconv.Itoa(id) + "/1"} {
		page := Render(path)
		uassert.True(t, strings.Contains(page, "open to dispute"), path)
		uassert.True(t, strings.Contains(page, "votes against 0/2"), path)
		uassert.False(t, strings.Contains(page, "[win](http://evil)"), path)
		uassert.False(t, strings.Contains(page, "<b>"), path)
	}
	uassert.True(t, strings.Contains(Render(strconv.Itoa(id)+"/2"), "No check-ins"))
	uassert.Equal(t, "# Round not found\n", Render(strconv.Itoa(id)+"/4"))
	uassert.Equal(t, "# Round not found\n", Render(strconv.Itoa(id)+"/x"))
}
