package engine

import "testing"

// Server-binding regression check: the cgo build of the shared engine must reproduce the v10 replay digest that the native
// test, the ARM64 CI trace and the phone's debug overlay use.
func TestReplayBinding(t *testing.T) {
	if v := Version(); v != ExpectedVersion {
		t.Fatalf("engine version %d, server bound to %d", v, ExpectedVersion)
	}
	if d := ReplayDigest(); d != ExpectedReplay {
		t.Fatalf("replay digest %s, expected %s", d, ExpectedReplay)
	}
}

func TestRackIsDeterministic(t *testing.T) {
	a, b := New(), New()
	defer a.Close()
	defer b.Close()
	if a.Digest() != b.Digest() {
		t.Fatal("two racks differ")
	}
	a.Strike(0, .9, 0, 0)
	for n := 0; n < 20000 && a.Moving(); n++ {
		a.Step()
	}
	if a.Digest() == b.Digest() {
		t.Fatal("a break did not change the table")
	}
}
