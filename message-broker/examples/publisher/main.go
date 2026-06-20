package main

import (
	"flag"
	"fmt"
	"log"
	"strconv"
	"time"

	"github.com/message-broker/sdk"
)

func main() {
	brokerURL := flag.String("broker", "http://localhost:8081", "Broker URL")
	qmURL := flag.String("qm", "http://localhost:8080", "Queue Manager URL")
	topic := flag.String("topic", "events", "Topic name")
	count := flag.Int("count", 10, "Number of messages to publish")
	flag.Parse()

	cfg := sdk.DefaultConfig(*brokerURL, *qmURL)
	pub := sdk.NewPublisher(cfg)

	log.Printf("Publishing %d messages to topic '%s'", *count, *topic)
	start := time.Now()

	for i := 0; i < *count; i++ {
		payload := fmt.Sprintf(`{"index":%d,"message":"hello from publisher","ts":%d}`,
			i, time.Now().UnixMilli())
		id, err := pub.Publish(*topic, payload)
		if err != nil {
			log.Printf("ERROR publishing message %d: %v", i, err)
			continue
		}
		if i%100 == 0 {
			log.Printf("Published %d messages (last id=%s)", i+1, strconv.FormatInt(id, 10))
		}
	}

	elapsed := time.Since(start)
	log.Printf("Done! Published %d messages in %v (%.0f msg/s)",
		*count, elapsed, float64(*count)/elapsed.Seconds())
}
