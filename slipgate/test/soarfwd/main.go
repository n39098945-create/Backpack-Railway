// soarfwd: test client for the Soar tunnels. Every TCP connection to -listen is carried
// through the tunnel to -target.
package main

import (
	"context"
	"encoding/base64"
	"flag"
	"io"
	"log"
	"net"
	"time"

	"github.com/getlantern/soar"
)

func main() {
	zone := flag.String("zone", "", "tunnel domain")
	pubkey := flag.String("pubkey", "", "server public key (base64)")
	resolver := flag.String("resolver", "", "DNS server host:port")
	target := flag.String("target", "", "destination host:port")
	listen := flag.String("listen", "127.0.0.1:7000", "local address")
	flag.Parse()

	key, err := base64.StdEncoding.DecodeString(*pubkey)
	if err != nil {
		log.Fatal(err)
	}
	client, err := soar.NewClient(soar.Config{Zone: *zone, ServerKey: key, Resolvers: []string{*resolver}})
	if err != nil {
		log.Fatal(err)
	}
	ln, err := net.Listen("tcp", *listen)
	if err != nil {
		log.Fatal(err)
	}
	for {
		local, err := ln.Accept()
		if err != nil {
			log.Fatal(err)
		}
		go func() {
			defer local.Close()
			ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
			defer cancel()
			remote, err := client.DialContext(ctx, "tcp", *target)
			if err != nil {
				log.Print(err)
				return
			}
			defer remote.Close()
			done := make(chan struct{}, 2)
			go func() { io.Copy(remote, local); done <- struct{}{} }()
			go func() { io.Copy(local, remote); done <- struct{}{} }()
			<-done
		}()
	}
}
