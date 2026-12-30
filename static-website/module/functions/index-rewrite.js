// CloudFront Function (viewer-request, cloudfront-js-2.0). Static site generators write pages as
// /about/index.html, and a private S3 bucket doesn't look for index files by itself.
//
//   /about/                 -> serves /about/index.html
//   /about                  -> redirects to /about/, keeping the query string
//   /images/a.webp          -> unchanged
//   //evil.example/page     -> treated as /evil.example/page
function handler(event) {
  var request = event.request;

  // Browsers read a redirect to "//host/page" as another website, so allow only one leading slash.
  var uri = request.uri.replace(/^[\/\\]+/, "/");
  request.uri = uri;

  if (uri.endsWith("/")) {
    request.uri = uri + "index.html";
    return request;
  }

  var isFile = uri.substring(uri.lastIndexOf("/") + 1).includes(".");
  if (isFile) return request;

  var query = queryString(request.querystring);
  return {
    statusCode: 301,
    statusDescription: "Moved Permanently",
    headers: { location: { value: uri + "/" + (query ? "?" + query : "") } },
  };
}

function queryString(params) {
  var pairs = [];
  Object.keys(params).forEach(function (key) {
    var values = params[key].multiValue || [params[key]];
    values.forEach(function (item) {
      pairs.push(item.value === "" ? key : key + "=" + item.value);
    });
  });
  return pairs.join("&");
}
