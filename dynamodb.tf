resource "aws_dynamodb_table" "orders" {
  name         = "orders"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "order_id"

  attribute {
    name = "order_id"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }
}


locals {
  demo_orders = {
    "1001" = { customer = "Amara Okafor", total = "49.99", status = "shipped" }
    "1002" = { customer = "Tom Fletcher", total = "120", status = "processing" }
    "1003" = { customer = "Priya Shah", total = "15.5", status = "delivered" }
  }
}

resource "aws_dynamodb_table_item" "demo_order" {
  for_each   = local.demo_orders
  table_name = aws_dynamodb_table.orders.name
  hash_key   = aws_dynamodb_table.orders.hash_key

  item = jsonencode({
    order_id = { S = each.key }
    customer = { S = each.value.customer }
    total    = { N = each.value.total }
    status   = { S = each.value.status }
  })
}