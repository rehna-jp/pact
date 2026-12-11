# Pact

Group habit accountability with stakes, as a Gno.land realm. Friends put test
GNOT on a habit, check in each round, and call out check-ins they don't believe.

**Status: step 2 of 5.** Groups, staking, refunds, check-ins and disputes work.
Payouts are not written yet.

> **Test money only.** In this version, stakes in a group that reaches 3 members
> cannot be withdrawn. Use the smallest stake (0.1 GNOT) while testing.

## Rules in this version

- A group is invite only: the creator lists friends' addresses (2 to 9).
- The ugnot sent with `CreateGroup` sets the stake and pays the creator's share.
- Each friend sends exactly that amount with `Join` before joining closes.
- At least 3 members must stake. If not, each one calls `Refund`.
- The habit runs for 1 to 60 rounds, each 1 minute to 7 days long.
- A member can check in once per round with a note or link (up to 200 bytes).
- A check-in counts unless it is rejected within the dispute window (24 hours by
  default, set per group, shown on the group page before anyone joins).
- It is rejected when two thirds (rounded up) of the *other* members vote against
  it. With 3 members, both others must. Nobody votes on their own check-in.
- A rejected check-in cannot be redone.
- Stake: 0.1 to 1,000,000 GNOT. Name: up to 50 bytes.
- Only a direct wallet call can stake (another contract cannot).

| Function | Arguments | Send |
|---|---|---|
| `CreateGroup` | name, invitees (comma separated), joinMinutes, roundMinutes, rounds, disputeMinutes (0 = 24 hours) | your stake |
| `Join` | group id | exactly the stake |
| `Refund` | group id | nothing |
| `CheckIn` | group id, proof | nothing |
| `Dispute` | group id, member address, round | nothing |

Pages: `<realm>` lists groups, `<realm>:1` shows group 1, `<realm>:1/2` shows
its round 2 check-ins.

## Deploy to Onyx

1. Install the tools (Linux or macOS; on Windows use WSL):

       curl -fsSL https://raw.githubusercontent.com/gnolang/gno/master/misc/install.sh | sh -s -- --version v1.8.0
       export PATH="$HOME/.gno/bin:$PATH"   # also add this to your shell profile

2. Create a key and save the 24 words somewhere safe. Do not reuse a wallet that
   holds real money.

       gnokey add <key-name>
       gnokey list

3. Get test GNOT for that `g1...` address at https://faucet.gno.land (pick Onyx).

4. Deploy:

       sh deploy.sh <your-g1-address> <key-name>

5. Wait a few seconds, then open the printed page. A new package is switched on
   shortly after upload; if a call fails straight away, retry.

A deployed realm cannot be edited. To ship a change, deploy a new version:
`sh deploy.sh <address> <key-name> v1`.

## Try it

Set these once (use your own realm address):

    PKG=gno.land/r/<deployer-address>/pact/v0
    OPTS="-gas-wanted 15000000 -gas-fee 40000ugnot -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 -broadcast"

A short demo group: 0.1 GNOT stake, 5 minutes to join, 3 rounds of 5 minutes,
2 minutes to dispute.

    gnokey maketx call -pkgpath $PKG -func CreateGroup -args "Morning run" -args "<friend1>,<friend2>" -args 5 -args 5 -args 3 -args 2 -send 100000ugnot $OPTS <your-key>

Each friend joins before joining closes:

    gnokey maketx call -pkgpath $PKG -func Join -args 1 -send 100000ugnot $OPTS friend1

After the 5 minutes are up, check in:

    gnokey maketx call -pkgpath $PKG -func CheckIn -args 1 -args "ran 3km" $OPTS <your-key>

Dispute someone's round 1 check-in:

    gnokey maketx call -pkgpath $PKG -func Dispute -args 1 -args <their-address> -args 1 $OPTS friend1

## Costs

On top of the stake and gas, the chain locks a storage deposit for the data a
call saves. Measured on a local test chain: deploying about 2.6 GNOT, creating a
group about 0.6 to 0.7 GNOT, **each check-in about 0.14 GNOT**, each dispute vote
about 0.01 to 0.05 GNOT.

## Run the tests

    git clone --depth 1 --branch v1.8.0 https://github.com/gnolang/gno
    cd gno && make install.gno
    mkdir -p examples/gno.land/r/demo/pact/v0
    cp <this-folder>/realm/* examples/gno.land/r/demo/pact/v0/
    cd examples && gno test -v ./gno.land/r/demo/pact/v0

## What it cannot do

The contract cannot know whether a habit really happened. That will rest on
group members checking each other, so join people you trust. A check-in nobody
disputes counts, even if it is false. A majority can also gang up on one member.
