package main

type User struct {
	Username string
	Password string
}

var users []User

func saveUser(user User) {

	users = append(users, user)
}

func findUser(username string) *User {

	for _, user := range users {

		if user.Username == username {
			return &user
		}
	}

	return nil
}
