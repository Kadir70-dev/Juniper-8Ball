package game

import (
	"encoding/json"
	"os"
	"strconv"
	"testing"
)

// The shared rulings in tests/rules_vectors.json are also run by the offline Godot rules (client/rules_vectors_test.gd).
type vector struct {
	Name    string         `json:"name"`
	Opening bool           `json:"opening"`
	Groups  [2]int         `json:"groups"`
	Turn    int            `json:"turn"`
	OnBlack bool           `json:"on_black"`
	Called  int            `json:"called"`
	First   int            `json:"first"`
	Rail    bool           `json:"rail"`
	Rails   int            `json:"rails"`
	Pots    []int          `json:"pots"`
	Holes   map[string]int `json:"holes"`
	Expect  struct {
		Turn    int    `json:"turn"`
		Hand    bool   `json:"hand"`
		Winner  int    `json:"winner"`
		Groups  [2]int `json:"groups"`
		Why     string `json:"why"`
		Respot8 bool   `json:"respot8"`
	} `json:"expect"`
}

func TestSharedRulingVectors(t *testing.T) {
	raw, err := os.ReadFile("../../tests/rules_vectors.json")
	if err != nil {
		t.Fatal(err)
	}
	var file struct {
		Version int      `json:"version"`
		Cases   []vector `json:"cases"`
	}
	if err := json.Unmarshal(raw, &file); err != nil {
		t.Fatal(err)
	}
	if file.Version != 1 || len(file.Cases) < 40 {
		t.Fatalf("vector file: version %d, %d cases", file.Version, len(file.Cases))
	}
	for _, v := range file.Cases {
		s := State{Turn: v.Turn, Groups: v.Groups, Opening: v.Opening, Winner: -1}
		f := Facts{First: v.First, Rail: v.Rail, Rails: v.Rails, Pots: v.Pots, OnBlack: v.OnBlack, Called: v.Called}
		for i := range f.Hole {
			f.Hole[i] = -1
		}
		for k, h := range v.Holes {
			i, _ := strconv.Atoi(k)
			f.Hole[i] = h
		}
		o := Resolve(&s, f)
		e := v.Expect
		if s.Turn != e.Turn || s.Hand != e.Hand || s.Winner != e.Winner || s.Groups != e.Groups || o.Why != e.Why || o.Respot8 != e.Respot8 || s.Opening {
			t.Errorf("%s:\n  got  turn %d hand %v winner %d groups %v why %q respot %v opening %v\n  want turn %d hand %v winner %d groups %v why %q respot %v",
				v.Name, s.Turn, s.Hand, s.Winner, s.Groups, o.Why, o.Respot8, s.Opening, e.Turn, e.Hand, e.Winner, e.Groups, e.Why, e.Respot8)
		}
	}
}
