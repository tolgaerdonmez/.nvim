from app import double


class TestDouble:
    def test_small(self):
        assert double(1) == 2

    def test_large(self):
        value = 100
        assert double(value) == 200
