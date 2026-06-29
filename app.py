from auth import login
from database import save_user


def register_user(username, password):

    user = {
        "username": username,
        "password": password
    }

    save_user(user)

    return {
        "message": "registered"
    }


def main():

    username = "admin"
    password = "admin123"

    login(username, password)


if __name__ == "__main__":
    main()