-- Client-only shared table: the local player's predicted combat state, so their own
-- animations react instantly instead of waiting for the server round trip.
return {
	state = "Idle",
	dir = "Right",
	t = 0, -- server-time stamp of the prediction
}
