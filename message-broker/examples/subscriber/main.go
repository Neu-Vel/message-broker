package main

import (
	"flag"
	"fmt"
	"log"
	"time"

	"github.com/message-broker/sdk"
)

func main() {
	brokerURL := flag.String("broker", "http://localhost:8081", "Broker URL")
	qmURL := flag.String("qm", "http://localhost:8080", "Queue Manager URL")
	topic := flag.String("topic", "events", "Topic name")
	groupID := flag.String("group", "group-a", "Consumer group ID")
	batch := flag.Int("batch", 10, "Batch size per poll")
	interval := flag.Duration("interval", 500*time.Millisecond, "Poll interval")
	flag.Parse()

	cfg := sdk.DefaultConfig(*brokerURL, *qmURL)
	sub := sdk.NewSubscriber(cfg, *groupID)

	log.Printf("Subscriber starting: group=%s, topic=%s, batch=%d, interval=%v",
		*groupID, *topic, *batch, *interval)

	totalProcessed := 0

	sub.Poll(*topic, *batch, *interval, func(msgs []sdk.Message) error {
		for _, msg := range msgs {
			fmt.Printf("[%s] msg id=%d payload=%s\n", *groupID, msg.ID, msg.Payload)
			totalProcessed++
		}
		log.Printf("[%s] Processed batch of %d (total: %d)", *groupID, len(msgs), totalProcessed)
		return nil
	})
}
