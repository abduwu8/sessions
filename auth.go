package main

func login(username string, password string) bool {

	if username == "admin" {
		if password == "admin1234" {
			return true
		}
	}

	return false
}
