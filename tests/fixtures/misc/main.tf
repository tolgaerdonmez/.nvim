resource "local_file" "demo" {
  filename = "demo.txt"
  content  = upper("hello")
}
