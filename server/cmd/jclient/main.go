// jclient is a headless game client: it joins a private room, checks the rack, plays legal shots on its turns with the
// built-in shooter, replays every result on its own copy of the engine and prints the outcome.
package main

import (
	"flag"
	"fmt"
	"io"
	"os"

	"juniper/server/client"
)

func main() {
	addr := flag.String("addr", "127.0.0.1:7777", "server address")
	roomCode := flag.String("room", "", "private room code (both clients use the same one)")
	name := flag.String("name", "", "player name")
	tracePath := flag.String("trace", "", "write one JSON line per shot to this file")
	maxShots := flag.Int("max-shots", 400, "give up after this many shots")
	flag.Parse()
	if *roomCode == "" || *name == "" {
		fmt.Fprintln(os.Stderr, "usage: jclient -room CODE -name NAME [-addr host:port] [-trace file]")
		os.Exit(2)
	}
	c, err := client.Dial(*addr, *name)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	defer c.Close()
	if err := c.Join(*roomCode); err != nil {
		fmt.Fprintln(os.Stderr, "join:", err)
		os.Exit(1)
	}
	fmt.Printf("%s: seat %d in room %s, rack digest %s (matches the server)\n", *name, c.Seat, *roomCode, c.Table.Digest())
	if err := c.WaitStart(); err != nil {
		fmt.Fprintln(os.Stderr, "start:", err)
		os.Exit(1)
	}
	var trace *os.File
	if *tracePath != "" {
		if trace, err = os.Create(*tracePath); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		defer trace.Close()
	}
	var w io.Writer // stays a true nil interface when no trace file is requested
	if trace != nil {
		w = trace
	}
	if _, err := c.Play(w, *maxShots); err != nil {
		fmt.Fprintln(os.Stderr, "play:", err)
		os.Exit(1)
	}
	r := c.Final
	fmt.Printf("%s: rack finished after %d shots. Winner: seat %d (%s). Final digest %s, replayed locally and equal to the server's.\n",
		*name, c.Played, r.Winner, map[bool]string{true: "me", false: "opponent"}[r.Winner == c.Seat], r.Digest)
}
