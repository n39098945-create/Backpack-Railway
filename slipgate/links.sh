#!/bin/sh
# All slipnet:// links of this app (they contain the password).
cat /etc/x-ui/slipgate/links.txt 2>/dev/null || echo "No links: SlipGate has not started on this machine (see the logs)."
