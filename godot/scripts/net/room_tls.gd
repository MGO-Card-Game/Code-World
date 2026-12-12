extends RefCounted

## Private deployments distribute the public certificate with the client.
## Other WSS endpoints retain Godot's normal system-CA and hostname checks.
const CERT_NAME := "dicebound-room.invalid"
const BUNDLED_CERT := "res://data/room_server.pem"


static func trusted_client(path: String) -> TLSOptions:
	var certificate := X509Certificate.new()
	if certificate.load(path) != OK:
		return null
	return TLSOptions.client(certificate, CERT_NAME)
