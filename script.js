// Sonelix Website - Minimal JavaScript
// All functionality is handled by HTML and CSS.
// This file prevents 404 errors from the script.js reference.

// Initialize tooltips and simple interactions
document.addEventListener('DOMContentLoaded', function() {
  // Simple focus-visible for keyboard navigation
  const links = document.querySelectorAll('a');
  
  links.forEach(link => {
    link.addEventListener('focus', function() {
      this.setAttribute('data-previous-outline', this.style.outline);
      this.style.outline = '2px solid #e53935';
    });
    
    link.addEventListener('blur', function() {
      this.style.outline = this.getAttribute('data-previous-outline') || '';
    });
  });
  
  // Smooth scroll for anchor links
  document.querySelectorAll('a[href^="#"]').forEach(anchor => {
    anchor.addEventListener('click', function(e) {
      e.preventDefault();
      const target = document.querySelector(this.getAttribute('href'));
      if (target) {
        target.scrollIntoView({ behavior: 'smooth' });
      }
    });
  });
});