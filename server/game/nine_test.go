package game

import (
	"encoding/json"
	"os"
	"strconv"
	"testing"
)

// tests/nine_vectors.json is also run by the offline Godot rules (client/nine_test.gd).
type nineVector struct {
	Name    string         `json:"name"`
	Opening bool           `json:"opening"`
	Turn    int            `json:"turn"`
	First   int            `json:"first"`
	Rail    bool           `json:"rail"`
	Rails   int            `json:"rails"`
	Pots    []int          `json:"pots"`
	Holes   map[string]int `json:"holes"`
	Expect  struct {
		Turn    int    `json:"turn"`
		Hand    bool   `json:"hand"`
		Winner  int    `json:"winner"`
		Why     string `json:"why"`
		Respot9 bool   `json:"respot9"`
	} `json:"expect"`
}

func TestNineBallVectors(t *testing.T) {
	raw, err := os.ReadFile("../../tests/nine_vectors.json")
	if err != nil {
		t.Fatal(err)
	}
	var file struct {
		Version int          `json:"version"`
		Cases   []nineVector `json:"cases"`
	}
	if err := json.Unmarshal(raw, &file); err != nil {
		t.Fatal(err)
	}
	if file.Version != 1 || len(file.Cases) < 20 {
		t.Fatalf("vector file: version %d, %d cases", file.Version, len(file.Cases))
	}
	for _, v := range file.Cases {
		s := NineState{Turn: v.Turn, Opening: v.Opening, Winner: -1}
		f := Facts{First: v.First, Rail: v.Rail, Rails: v.Rails, Pots: v.Pots, Called: -1}
		for i := range f.Hole {
			f.Hole[i] = -1
		}
		for i := NineBalls + 1; i < 16; i++ {
			f.Hole[i] = 0 // not racked
		}
		for k, h := range v.Holes {
			i, _ := strconv.Atoi(k)
			f.Hole[i] = h
		}
		o := ResolveNine(&s, f)
		e := v.Expect
		if s.Turn != e.Turn || s.Hand != e.Hand || s.Winner != e.Winner || o.Why != e.Why || o.Respot9 != e.Respot9 || s.Opening {
			t.Errorf("%s: turn %d hand %v winner %d why %q respot %v; want turn %d hand %v winner %d why %q respot %v",
				v.Name, s.Turn, s.Hand, s.Winner, o.Why, o.Respot9, e.Turn, e.Hand, e.Winner, e.Why, e.Respot9)
		}
	}
}

func TestLowestIgnoresUnrackedBalls(t *testing.T) {
	var f Facts
	for i := range f.Hole {
		f.Hole[i] = 0
	}
	f.Hole[0] = -1
	f.Hole[12] = -1 // a stripe that is not part of 9-ball must never be the ball on
	if got := Lowest(f); got != 0 {
		t.Fatalf("Lowest = %d, want 0", got)
	}
	f.Hole[7] = -1
	if got := Lowest(f); got != 7 {
		t.Fatalf("Lowest = %d, want 7", got)
	}
}
