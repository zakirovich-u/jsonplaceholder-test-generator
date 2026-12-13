import requests

BASE_URL = "https://jsonplaceholder.typicode.com"


def test_posts_list_contract():
    response = requests.get(f"{BASE_URL}/posts", timeout=10)
    assert response.status_code == 200
    data = response.json()
    assert len(data) == 100
    first_post = data[0]
    assert isinstance(first_post["userId"], int)
    assert isinstance(first_post["id"], int)
    assert isinstance(first_post["title"], str)
    assert isinstance(first_post["body"], str)


def test_todo_by_id_contract():
    response = requests.get(f"{BASE_URL}/todos/1", timeout=10)
    assert response.status_code == 200
    data = response.json()
    assert data["id"] == 1
    assert isinstance(data["userId"], int)
    assert isinstance(data["title"], str)
    assert isinstance(data["completed"], bool)


def test_comments_filter_by_post_id():
    response = requests.get(f"{BASE_URL}/comments?postId=1", timeout=10)
    assert response.status_code == 200
    data = response.json()
    assert isinstance(data, list)
    for comment in data:
        assert comment["postId"] == 1


if __name__ == "__main__":
    pytest.main([__file__, "-v"])