package main

import "fmt"

func registerUser(username string, password string) {

	user := User{
		Username: username,
		Password: password,
	}

	saveUser(user)

	fmt.Println("User registered")
}

func main() {

	username := "admin"
	password := "admin1234"

	login(username, password)

	registerUser(username, password)
}
