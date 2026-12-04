package main

import (
	"bufio"
	"compress/bzip2"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"math"
	"os"
	"strings"
	"time"

	dem "github.com/markus-wa/demoinfocs-golang/v5/pkg/demoinfocs"
	"github.com/markus-wa/demoinfocs-golang/v5/pkg/demoinfocs/common"
	"github.com/markus-wa/demoinfocs-golang/v5/pkg/demoinfocs/events"
	"github.com/markus-wa/demoinfocs-golang/v5/pkg/demoinfocs/msg"
)

type result struct {
	Map    string   `json:"map"`
	Blocks []string `json:"blocks"`
	Digest string   `json:"digest"`
	Heat   [][3]int `json:"heat"`
	Moves  [][5]int `json:"moves"`
}

// Every alive player's position, sampled once per heatInterval of live
// round time (freeze time and warmup are skipped), as [x, y, team].
const (
	heatInterval   = 5 * time.Second
	heatMaxSamples = 200000
	heatTeamT      = 2
	heatTeamCT     = 3
)

// Each alive player's step since the previous moveInterval, as
// [x1, y1, x2, y2, team], so the app can draw the routes people walk.
// Steps shorter than moveMinStep are standing still; longer than
// moveMaxStep are a respawn or a teleport.
const (
	moveInterval = time.Second
	moveMaxMoves = 200000
	moveMinStep  = 16
	moveMaxStep  = 600
)

type trailPoint struct {
	x, y float64
	team int
}

func main() {
	if len(os.Args) != 2 {
		os.Exit(2)
	}
	if err := run(os.Args[1]); err != nil {
		os.Exit(1)
	}
}

func run(path string) error {
	file, err := os.Open(path)
	if err != nil {
		return err
	}
	defer file.Close()

	buffer := bufio.NewReader(file)
	var reader io.Reader = buffer
	if magic, _ := buffer.Peek(3); string(magic) == "BZh" {
		reader = bzip2.NewReader(buffer)
	}
	limited := &io.LimitedReader{R: reader, N: 3 * 1024 * 1024 * 1024}
	hash := sha256.New()
	demoReader := bufio.NewReader(io.TeeReader(limited, hash))
	magic, err := demoReader.Peek(8)
	if err != nil || string(magic) != "PBDEMS2\x00" {
		return errors.New("expected a CS2 demo")
	}
	info, err := parse(demoReader)
	if err != nil {
		return err
	}
	if _, err := io.Copy(io.Discard, demoReader); err != nil || limited.N == 0 {
		return errors.New("invalid or oversized demo")
	}
	info.Digest = hex.EncodeToString(hash.Sum(nil))
	return json.NewEncoder(os.Stdout).Encode(info)
}

func parse(reader io.Reader) (result, error) {
	config := dem.DefaultParserConfig
	config.MsgQueueBufferSize = 512
	parser := dem.NewParserWithConfig(reader, config)
	defer parser.Close()

	var data result
	var block strings.Builder
	var active bool
	var split bool
	var rounds int
	var attempt byte
	var plant byte
	var live bool
	var nextSample time.Duration
	var nextMove time.Duration
	trail := map[int]trailPoint{}

	finishBlock := func() {
		if block.Len() > 0 {
			data.Blocks = append(data.Blocks, block.String())
			block.Reset()
		}
	}
	parser.RegisterNetMessageHandler(func(e *msg.CDemoFileHeader) {
		data.Map = e.GetMapName()
	})
	parser.RegisterNetMessageHandler(func(e *msg.CSVCMsg_ServerInfo) {
		if data.Map == "" {
			data.Map = e.GetMapName()
		}
	})
	parser.RegisterEventHandler(func(events.RoundStart) {
		active = true
		live = false
		attempt = 0
		plant = 0
		clear(trail)
	})
	parser.RegisterEventHandler(func(events.RoundFreezetimeEnd) {
		live = true
		nextSample = parser.CurrentTime()
		nextMove = nextSample
		clear(trail)
	})
	parser.RegisterEventHandler(func(events.FrameDone) {
		if !live || !active || len(data.Moves) >= moveMaxMoves {
			return
		}
		now := parser.CurrentTime()
		if now < nextMove {
			return
		}
		nextMove = now + moveInterval
		game := parser.GameState()
		if game.IsWarmupPeriod() || !game.IsMatchStarted() {
			return
		}
		for _, player := range game.Participants().Playing() {
			if player == nil {
				continue
			}
			if !player.IsAlive() {
				delete(trail, player.UserID)
				continue
			}
			team := teamOf(player.Team)
			position := player.Position()
			if team == 0 || math.IsNaN(position.X) || math.IsNaN(position.Y) ||
				math.Abs(position.X) > 65536 || math.Abs(position.Y) > 65536 {
				delete(trail, player.UserID)
				continue
			}
			point := trailPoint{position.X, position.Y, team}
			previous, ok := trail[player.UserID]
			if ok && previous.team == team {
				step := math.Hypot(point.x-previous.x, point.y-previous.y)
				if step < moveMinStep {
					continue
				}
				if step <= moveMaxStep {
					data.Moves = append(data.Moves, [5]int{
						int(math.Round(previous.x)), int(math.Round(previous.y)),
						int(math.Round(point.x)), int(math.Round(point.y)), team,
					})
					if len(data.Moves) >= moveMaxMoves {
						return
					}
				}
			}
			trail[player.UserID] = point
		}
	})
	parser.RegisterEventHandler(func(events.FrameDone) {
		if !live || !active || len(data.Heat) >= heatMaxSamples {
			return
		}
		now := parser.CurrentTime()
		if now < nextSample {
			return
		}
		nextSample = now + heatInterval
		game := parser.GameState()
		if game.IsWarmupPeriod() || !game.IsMatchStarted() {
			return
		}
		for _, player := range game.Participants().Playing() {
			if player == nil || !player.IsAlive() {
				continue
			}
			team := teamOf(player.Team)
			if team == 0 {
				continue
			}
			position := player.Position()
			if math.IsNaN(position.X) || math.IsNaN(position.Y) ||
				math.Abs(position.X) > 65536 || math.Abs(position.Y) > 65536 {
				continue
			}
			data.Heat = append(data.Heat, [3]int{
				int(math.Round(position.X)), int(math.Round(position.Y)), team,
			})
			if len(data.Heat) >= heatMaxSamples {
				return
			}
		}
	})
	parser.RegisterEventHandler(func(events.TeamSideSwitch) { split = true })
	parser.RegisterEventHandler(func(events.MatchStart) { split = true })
	parser.RegisterEventHandler(func(e events.BombPlantBegin) {
		attempt = site(e.Site)
	})
	parser.RegisterEventHandler(func(e events.BombPlanted) {
		plant = site(e.Site)
	})
	parser.RegisterEventHandler(func(e events.RoundEnd) {
		live = false
		game := parser.GameState()
		if !active || game.IsWarmupPeriod() || !game.IsMatchStarted() {
			return
		}
		active = false
		if e.Winner != common.TeamTerrorists && e.Winner != common.TeamCounterTerrorists {
			split = true
			return
		}
		if split {
			finishBlock()
			split = false
		}
		outcome := plant
		if outcome == 0 {
			outcome = attempt
		}
		if outcome == 0 {
			outcome = 'o'
		}
		block.WriteByte(outcome)
		rounds++
		if rounds > 500 {
			parser.Cancel()
		}
	})
	if err := parser.ParseToEnd(); err != nil {
		return result{}, err
	}
	finishBlock()
	if data.Heat == nil {
		data.Heat = [][3]int{}
	}
	if data.Moves == nil {
		data.Moves = [][5]int{}
	}
	if rounds == 0 || rounds > 500 || data.Map == "" {
		return result{}, errors.New("no supported rounds")
	}
	return data, nil
}

func teamOf(team common.Team) int {
	switch team {
	case common.TeamTerrorists:
		return heatTeamT
	case common.TeamCounterTerrorists:
		return heatTeamCT
	default:
		return 0
	}
}

func site(value events.Bombsite) byte {
	switch value {
	case events.BombsiteA:
		return 'a'
	case events.BombsiteB:
		return 'b'
	default:
		return 0
	}
}
