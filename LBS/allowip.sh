IP="$1"
printf '%s\n' "pass in on lan proto tcp from ${IP} to (self) port 443" | pfctl -f -
