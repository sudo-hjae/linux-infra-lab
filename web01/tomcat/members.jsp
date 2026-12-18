<%@ page contentType="text/html; charset=UTF-8" import="java.sql.*" %>
<html><body>
<h1>Members (from db01)</h1>
<table border="1">
<tr><th>ID</th><th>Name</th><th>Role</th></tr>
<%
String url = "jdbc:mariadb://192.168.56.20:3306/infradb?sslMode=disable";
try {
  Class.forName("org.mariadb.jdbc.Driver");
  try (Connection conn = DriverManager.getConnection(url, "webuser", "********");
       Statement st = conn.createStatement();
       ResultSet rs = st.executeQuery("SELECT id, name, role FROM members")) {
    while (rs.next()) {
%>
<tr><td><%= rs.getInt("id") %></td><td><%= rs.getString("name") %></td><td><%= rs.getString("role") %></td></tr>
<%
    }
  }
} catch (Exception e) {
  out.println("<p>DB error: " + e.getMessage() + "</p>");
}
%>
</table>
</body></html>
