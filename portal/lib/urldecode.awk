# urldecode.awk - percent-decode one application/x-www-form-urlencoded value
function hexval(c) { return index("0123456789abcdef", tolower(c)) - 1 }
{
	out = ""
	n = length($0)
	for (i = 1; i <= n; i++) {
		c = substr($0, i, 1)
		if (c == "%" && i + 2 <= n) {
			v = hexval(substr($0, i + 1, 1)) * 16 + hexval(substr($0, i + 2, 1))
			if (v >= 32 && v <= 126) out = out sprintf("%c", v)
			i += 2
		} else {
			out = out c
		}
	}
	printf "%s", out
}
