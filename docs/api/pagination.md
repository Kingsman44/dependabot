# Pagination

List endpoints accept these pagination parameters:

| Parameter | Description | Default |
| --- | --- | --- |
| `page` | Page number to return. | `1` |
| `per_page` | Number of items per page; maximum: `100`. | `25` |
| `offset` | Number of items to skip. | `0` |

This example requests the second page with 25 projects per page:

```sh
curl "https://example.com/api/v2/projects?page=2&per_page=25"
```
